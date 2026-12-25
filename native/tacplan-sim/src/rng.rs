use crate::fp32::Fp32;

#[derive(Copy, Clone, Debug, Eq, PartialEq, Hash)]
#[repr(C)]
pub struct DeterministicRng {
    pub x: u32,
    pub y: u32,
    pub z: u32,
    pub w: u32,
    pub cursor: u32,
}

impl DeterministicRng {
    #[inline]
    pub const fn mix32(v: u32) -> u32 {
        let mut n = v.wrapping_add(0x9E37_79B9);
        n = (n ^ (n >> 16)).wrapping_mul(0x85EB_CA6B);
        n = (n ^ (n >> 13)).wrapping_mul(0xC2B2_AE35);
        n ^ (n >> 16)
    }

    #[inline]
    pub const fn from_seed(seed_id: u32) -> Self {
        let x = Self::mix32(seed_id);
        let y = Self::mix32(x ^ 0xA5A5_A5A5);
        let z = Self::mix32(y ^ 0x5A5A_5A5A);
        let mut w = Self::mix32(z ^ 0x3C3C_3C3C);
        if (x | y | z | w) == 0 {
            w = 1;
        }
        Self {
            x,
            y,
            z,
            w,
            cursor: 0,
        }
    }

    #[inline]
    pub const fn from_state(x: u32, y: u32, z: u32, mut w: u32, cursor: u32) -> Self {
        if (x | y | z | w) == 0 {
            w = 1;
        }
        Self { x, y, z, w, cursor }
    }

    #[inline]
    pub fn next_u32(&mut self) -> u32 {
        let t = self.x ^ (self.x << 11);
        self.x = self.y;
        self.y = self.z;
        self.z = self.w;
        self.w = self.w ^ (self.w >> 19) ^ t ^ (t >> 8);
        self.cursor = self.cursor.wrapping_add(1);
        self.w
    }

    #[inline]
    pub fn next_int(&mut self, bound: u32) -> u32 {
        if bound == 0 {
            return 0;
        }
        self.next_u32() % bound
    }

    #[inline]
    pub fn next_range(&mut self, min_val: i32, max_val: i32) -> i32 {
        if max_val <= min_val {
            return min_val;
        }
        let span = (max_val as i64 - min_val as i64 + 1) as u32;
        min_val + (self.next_int(span) as i32)
    }

    #[inline]
    pub fn next_fp32_01(&mut self) -> Fp32 {
        Fp32((self.next_u32() >> 16) as i32)
    }
}
