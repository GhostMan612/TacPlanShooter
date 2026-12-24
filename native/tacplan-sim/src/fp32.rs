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

pub fn sin_cos_bam(angle_bam: u16) -> (Fp32, Fp32) {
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

pub fn atan2_bam(y: Fp32, x: Fp32) -> i16 {
    if x.0 == 0 && y.0 == 0 {
        return 0;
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
    let total = base + z;
    (total as u16) as i16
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
        let lsq = self.len_sq_q16();
        if lsq <= 0 {
            return Fp32::ZERO;
        }
        Fp32(isqrt_u64((lsq as u64) << Fp32::SHIFT) as i32)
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
