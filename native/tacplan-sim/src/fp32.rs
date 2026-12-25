#[derive(Copy, Clone, Debug, Default, Eq, PartialEq, Ord, PartialOrd, Hash)]
#[repr(transparent)]
pub struct Fp32(pub i32);

impl Fp32 {
    pub const SHIFT: u32 = 16;
    pub const ONE_RAW: i32 = 1 << 16;
    pub const ZERO: Self = Self(0);
    pub const ONE: Self = Self(Self::ONE_RAW);
    pub const HALF: Self = Self(Self::ONE_RAW / 2);

    #[inline]
    pub const fn from_raw(raw: i32) -> Self {
        Self(raw)
    }

    #[inline]
    pub const fn raw(self) -> i32 {
        self.0
    }

    #[inline]
    pub const fn from_int(v: i32) -> Self {
        Self(v << Self::SHIFT)
    }

    #[inline]
    pub const fn from_ratio(num: i32, den: i32) -> Self {
        if den == 0 {
            return Self::ZERO;
        }
        Self((((num as i64) << Self::SHIFT) / (den as i64)) as i32)
    }

    #[inline]
    pub fn to_f32(self) -> f32 {
        (self.0 as f32) / (Self::ONE_RAW as f32)
    }

    #[inline]
    pub const fn add(self, rhs: Self) -> Self {
        Self(self.0.saturating_add(rhs.0))
    }

    #[inline]
    pub const fn sub(self, rhs: Self) -> Self {
        Self(self.0.saturating_sub(rhs.0))
    }

    #[inline]
    pub const fn neg(self) -> Self {
        Self(self.0.saturating_neg())
    }

    #[inline]
    pub const fn abs(self) -> Self {
        Self(self.0.saturating_abs())
    }

    #[inline]
    pub const fn mul(self, rhs: Self) -> Self {
        let prod = (self.0 as i64) * (rhs.0 as i64);
        Self((prod >> Self::SHIFT) as i32)
    }

    #[inline]
    pub const fn div(self, rhs: Self) -> Self {
        if rhs.0 == 0 {
            return Self::ZERO;
        }
        let num = (self.0 as i64) << Self::SHIFT;
        Self((num / (rhs.0 as i64)) as i32)
    }

    #[inline]
    pub fn sqrt(self) -> Self {
        if self.0 <= 0 {
            return Self::ZERO;
        }
        let shifted = (self.0 as u64) << Self::SHIFT;
        Self(isqrt_u64(shifted) as i32)
    }
}

pub const fn isqrt_u64(n: u64) -> u64 {
    if n < 2 {
        return n;
    }
    let mut x0 = 1u64 << ((64 - n.leading_zeros() + 1) / 2);
    loop {
        let x1 = (x0 + n / x0) >> 1;
        if x1 >= x0 {
            return x0;
        }
        x0 = x1;
    }
}

const CORDIC_GAIN_Q16: i64 = 39797;
const CORDIC_ATAN_BAM16: [i32; 15] = [
    8192, 4836, 2555, 1297, 651, 326, 163, 81, 41, 20, 10, 5, 3, 1, 1,
];

pub const FULL_CIRCLE_DEG_Q16: i64 = 360 * 65536;
pub const HALF_CIRCLE_DEG_Q16: i64 = 180 * 65536;

pub fn sin_cos_bam(angle_bam: u16) -> (Fp32, Fp32) {
    match angle_bam {
        0 => return (Fp32::ZERO, Fp32::ONE),
        16384 => return (Fp32::ONE, Fp32::ZERO),
        32768 => return (Fp32::ZERO, Fp32(-Fp32::ONE_RAW)),
        49152 => return (Fp32(-Fp32::ONE_RAW), Fp32::ZERO),
        _ => {}
    }
    let quad = angle_bam >> 14;
    let local = (angle_bam & 0x3FFF) as i32;
    let mut z: i32 = match quad {
        0 => local,
        1 => 16384 - local,
        2 => local,
        _ => 16384 - local,
    };
    let mut x: i64 = CORDIC_GAIN_Q16;
    let mut y: i64 = 0;
    for (k, &atan_step) in CORDIC_ATAN_BAM16.iter().enumerate() {
        let dx = x >> k;
        let dy = y >> k;
        if z >= 0 {
            x -= dy;
            y += dx;
            z -= atan_step;
        } else {
            x += dy;
            y -= dx;
            z += atan_step;
        }
    }
    let cx = x.clamp(0, Fp32::ONE_RAW as i64) as i32;
    let sy = y.clamp(0, Fp32::ONE_RAW as i64) as i32;
    match quad {
        0 => (Fp32(sy), Fp32(cx)),
        1 => (Fp32(sy), Fp32(-cx)),
        2 => (Fp32(-sy), Fp32(-cx)),
        _ => (Fp32(-sy), Fp32(cx)),
    }
}

pub fn atan2_bam_i32(y: Fp32, x: Fp32) -> i32 {
    if x.0 == 0 {
        return if y.0 > 0 {
            16384
        } else if y.0 < 0 {
            -16384
        } else {
            0
        };
    }
    if y.0 == 0 {
        return if x.0 >= 0 { 0 } else { 32768 };
    }
    let mut rx: i64 = x.0 as i64;
    let mut ry: i64 = y.0 as i64;
    let mut base: i32 = 0;
    if rx < 0 {
        rx = -rx;
        ry = -ry;
        base = if y.0 >= 0 { 32768 } else { -32768 };
    }
    while rx.abs() > (1 << 22) || ry.abs() > (1 << 22) {
        rx >>= 1;
        ry >>= 1;
    }
    let mut z: i32 = 0;
    for (k, &atan_step) in CORDIC_ATAN_BAM16.iter().enumerate() {
        let dx = rx >> k;
        let dy = ry >> k;
        if ry > 0 {
            rx += dy;
            ry -= dx;
            z += atan_step;
        } else if ry < 0 {
            rx -= dy;
            ry += dx;
            z -= atan_step;
        } else {
            break;
        }
    }
    let mut total = base + z;
    if total > 32768 {
        total -= 65536;
    } else if total < -32768 {
        total += 65536;
    }
    total
}

pub fn atan2_bam(y: Fp32, x: Fp32) -> i16 {
    (atan2_bam_i32(y, x) as u16) as i16
}

#[inline]
pub fn atan2_deg_q16(dy_q16: i32, dx_q16: i32) -> i32 {
    atan2_bam_i32(Fp32(dy_q16), Fp32(dx_q16)) * 360
}

#[inline]
pub fn deg_q16_to_bam(deg_q16: i32) -> u16 {
    let wrapped = (((deg_q16 as i64) % FULL_CIRCLE_DEG_Q16) + FULL_CIRCLE_DEG_Q16) % FULL_CIRCLE_DEG_Q16;
    (((wrapped + 180) / 360) & 0xFFFF) as u16
}

#[inline]
pub fn sin_cos_deg_q16(deg_q16: i32) -> (i32, i32) {
    let (s, c) = sin_cos_bam(deg_q16_to_bam(deg_q16));
    (s.0, c.0)
}

#[inline]
pub fn angle_diff_deg_q16(a_q16: i32, b_q16: i32) -> i32 {
    let d = ((((a_q16 as i64) - (b_q16 as i64) + HALF_CIRCLE_DEG_Q16) % FULL_CIRCLE_DEG_Q16)
        + FULL_CIRCLE_DEG_Q16)
        % FULL_CIRCLE_DEG_Q16
        - HALF_CIRCLE_DEG_Q16;
    d as i32
}

#[inline]
pub fn mul_div_i64(a: i32, b: i32, den: i32) -> i32 {
    if den == 0 {
        return 0;
    }
    (((a as i64) * (b as i64)) / (den as i64)) as i32
}

pub fn vec_metrics_q16(dx_q16: i32, dy_q16: i32) -> [i32; 4] {
    let v = FpVec2::new(Fp32(dx_q16), Fp32(dy_q16));
    let len = v.len();
    let norm = v.normalized();
    let deg = atan2_deg_q16(dy_q16, dx_q16);
    [len.0, norm.x.0, norm.y.0, deg]
}

pub fn step_toward_q16(px: i32, py: i32, tx: i32, ty: i32, step_q16: i32) -> [i32; 5] {
    let dx = tx.saturating_sub(px);
    let dy = ty.saturating_sub(py);
    let dist = FpVec2::new(Fp32(dx), Fp32(dy)).len().0;
    if dist <= 0 {
        return [tx, ty, step_q16, 0, 1];
    }
    let deg = atan2_deg_q16(dy, dx);
    if dist <= step_q16 {
        return [tx, ty, step_q16 - dist, deg, 1];
    }
    let nx = px.saturating_add(mul_div_i64(dx, step_q16, dist));
    let ny = py.saturating_add(mul_div_i64(dy, step_q16, dist));
    [nx, ny, 0, deg, 0]
}

pub fn cone_check_q16(
    ox: i32,
    oy: i32,
    tx: i32,
    ty: i32,
    facing_deg_q16: i32,
    half_limit_deg_q16: i32,
    max_range_q16: i32,
) -> bool {
    let dx = tx.saturating_sub(ox);
    let dy = ty.saturating_sub(oy);
    let v = FpVec2::new(Fp32(dx), Fp32(dy));
    if v.len_sq_q16() <= 6 {
        return true;
    }
    let dist = v.len().0;
    if dist > max_range_q16 {
        return false;
    }
    let bearing = atan2_deg_q16(dy, dx);
    angle_diff_deg_q16(bearing, facing_deg_q16).abs() <= half_limit_deg_q16
}

#[derive(Copy, Clone, Debug, Default, Eq, PartialEq, Hash)]
#[repr(C)]
pub struct FpVec2 {
    pub x: Fp32,
    pub y: Fp32,
}

impl FpVec2 {
    #[inline]
    pub const fn new(x: Fp32, y: Fp32) -> Self {
        Self { x, y }
    }

    #[inline]
    pub const fn from_ints(x: i32, y: i32) -> Self {
        Self {
            x: Fp32::from_int(x),
            y: Fp32::from_int(y),
        }
    }

    #[inline]
    pub const fn add(self, rhs: Self) -> Self {
        Self {
            x: self.x.add(rhs.x),
            y: self.y.add(rhs.y),
        }
    }

    #[inline]
    pub const fn sub(self, rhs: Self) -> Self {
        Self {
            x: self.x.sub(rhs.x),
            y: self.y.sub(rhs.y),
        }
    }

    #[inline]
    pub const fn scale(self, s: Fp32) -> Self {
        Self {
            x: self.x.mul(s),
            y: self.y.mul(s),
        }
    }

    #[inline]
    pub const fn dot_i64(self, rhs: Self) -> i64 {
        ((self.x.0 as i64) * (rhs.x.0 as i64) + (self.y.0 as i64) * (rhs.y.0 as i64)) >> Fp32::SHIFT
    }

    #[inline]
    pub const fn cross_i64(self, rhs: Self) -> i64 {
        ((self.x.0 as i64) * (rhs.y.0 as i64) - (self.y.0 as i64) * (rhs.x.0 as i64)) >> Fp32::SHIFT
    }

    #[inline]
    pub const fn len_sq_q16(self) -> i64 {
        self.dot_i64(self)
    }

    #[inline]
    pub fn len(self) -> Fp32 {
        let x = self.x.0 as i64;
        let y = self.y.0 as i64;
        let sum_sq = (x * x + y * y) as u64;
        if sum_sq == 0 {
            return Fp32::ZERO;
        }
        Fp32(isqrt_u64(sum_sq) as i32)
    }

    #[inline]
    pub fn dist(self, other: Self) -> Fp32 {
        self.sub(other).len()
    }

    #[inline]
    pub fn normalized(self) -> Self {
        let l = self.len();
        if l.0 <= 0 {
            return Self::default();
        }
        Self {
            x: self.x.div(l),
            y: self.y.div(l),
        }
    }
}
