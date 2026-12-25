use std::cmp::Ordering;

use crate::fp32::{Fp32, FpVec2};

#[derive(Copy, Clone, Debug, Eq, PartialEq, Hash)]
#[repr(C)]
pub struct Segment {
    pub a: FpVec2,
    pub b: FpVec2,
}

impl Segment {
    #[inline]
    pub const fn new(a: FpVec2, b: FpVec2) -> Self {
        Self { a, b }
    }
}

pub fn ray_hit_t(origin: FpVec2, dir: FpVec2, a: FpVec2, b: FpVec2) -> Option<Fp32> {
    let ba_x = (b.x.0 as i64) - (a.x.0 as i64);
    let ba_y = (b.y.0 as i64) - (a.y.0 as i64);
    let dx = dir.x.0 as i64;
    let dy = dir.y.0 as i64;
    let det = dx * ba_y - dy * ba_x;
    if det == 0 {
        return None;
    }
    let wx = (a.x.0 as i64) - (origin.x.0 as i64);
    let wy = (a.y.0 as i64) - (origin.y.0 as i64);
    let t_num = wx * ba_y - wy * ba_x;
    let u_num = wx * dy - wy * dx;

    let (t_num_pos, u_num_pos, det_pos) = if det > 0 {
        (t_num, u_num, det)
    } else {
        (-t_num, -u_num, -det)
    };

    if t_num_pos <= 0 {
        return None;
    }
    let u_tol = (det_pos >> 20).max(1);
    if u_num_pos < -u_tol || u_num_pos > det_pos + u_tol {
        return None;
    }

    let t_q16 = (((t_num_pos as i128) << Fp32::SHIFT) / (det_pos as i128)) as i64;
    if t_q16 <= 0 || t_q16 > i32::MAX as i64 {
        return None;
    }
    Some(Fp32(t_q16 as i32))
}

pub fn line_clear(from: FpVec2, to: FpVec2, segments: &[Segment]) -> bool {
    let dir = to.sub(from);
    if dir.x.0 == 0 && dir.y.0 == 0 {
        return true;
    }
    let min_x = from.x.0.min(to.x.0) - 64;
    let max_x = from.x.0.max(to.x.0) + 64;
    let min_y = from.y.0.min(to.y.0) - 64;
    let max_y = from.y.0.max(to.y.0) + 64;

    for seg in segments {
        let sx_min = seg.a.x.0.min(seg.b.x.0);
        let sx_max = seg.a.x.0.max(seg.b.x.0);
        let sy_min = seg.a.y.0.min(seg.b.y.0);
        let sy_max = seg.a.y.0.max(seg.b.y.0);
        if sx_max < min_x || sx_min > max_x || sy_max < min_y || sy_min > max_y {
            continue;
        }
        if let Some(t) = ray_hit_t(from, dir, seg.a, seg.b) {
            if t.0 > 4 && t.0 < Fp32::ONE_RAW - 4 {
                return false;
            }
        }
    }
    true
}

#[inline]
fn ray_half(dy: i64) -> u8 {
    // Matches atan2(dy, dx) ordering across (-PI, +PI]:
    // half 0: dy < 0 -> (-PI, 0)
    // half 1: dy >= 0 -> [0, +PI], including (-x, 0) at +PI
    if dy < 0 {
        0
    } else {
        1
    }
}

#[inline]
fn cmp_ray_angle(a: &(i64, i64), b: &(i64, i64)) -> Ordering {
    let ha = ray_half(a.1);
    let hb = ray_half(b.1);
    if ha != hb {
        return ha.cmp(&hb);
    }
    // Special case along the horizontal axis in half 1: (+x, 0) is angle 0,
    // (-x, 0) is angle +PI, and both have dy == 0 so cross == 0.
    if a.1 == 0 && b.1 == 0 {
        let sa = if a.0 >= 0 { 0u8 } else { 1u8 };
        let sb = if b.0 >= 0 { 0u8 } else { 1u8 };
        return sa.cmp(&sb);
    }
    let cross = (a.0 as i128) * (b.1 as i128) - (a.1 as i128) * (b.0 as i128);
    if cross > 0 {
        Ordering::Less
    } else if cross < 0 {
        Ordering::Greater
    } else {
        Ordering::Equal
    }
}

#[inline]
fn ray_hit_ratio(origin: FpVec2, rx: i64, ry: i64, seg: &Segment) -> Option<(i128, i128)> {
    let ba_x = ((seg.b.x.0 as i64) - (seg.a.x.0 as i64)) as i128;
    let ba_y = ((seg.b.y.0 as i64) - (seg.a.y.0 as i64)) as i128;
    let dx = rx as i128;
    let dy = ry as i128;
    let det = dx * ba_y - dy * ba_x;
    if det == 0 {
        return None;
    }
    let wx = ((seg.a.x.0 as i64) - (origin.x.0 as i64)) as i128;
    let wy = ((seg.a.y.0 as i64) - (origin.y.0 as i64)) as i128;
    let t_num = wx * ba_y - wy * ba_x;
    let u_num = wx * dy - wy * dx;

    let (t_pos, u_pos, d_pos) = if det > 0 {
        (t_num, u_num, det)
    } else {
        (-t_num, -u_num, -det)
    };
    if t_pos <= 0 {
        return None;
    }
    let u_tol = (d_pos >> 20).max(1);
    if u_pos < -u_tol || u_pos > d_pos + u_tol {
        return None;
    }
    Some((t_pos, d_pos))
}

pub fn compute_polygon(observer: FpVec2, segments: &[Segment], eps_bam: i16) -> Vec<FpVec2> {
    let step = eps_bam.max(1) as i64;
    let mut verts: Vec<(i32, i32)> = Vec::with_capacity(segments.len() * 2);
    for seg in segments {
        verts.push((seg.a.x.0, seg.a.y.0));
        verts.push((seg.b.x.0, seg.b.y.0));
    }
    verts.sort_unstable();
    verts.dedup();

    let mut rays: Vec<(i64, i64)> = Vec::with_capacity(verts.len() * 3);
    for (vx, vy) in verts {
        let dx = (vx as i64) - (observer.x.0 as i64);
        let dy = (vy as i64) - (observer.y.0 as i64);
        if (dx * dx + dy * dy) < (16i64 << 16) {
            continue;
        }
        // Normalize magnitude by pure bit-shifts into [2^20, 2^22) so a
        // perpendicular offset of step/2^16 (~1.5e-5 rad) stays exact in i64.
        let mut sx = dx;
        let mut sy = dy;
        let mut m = sx.unsigned_abs().max(sy.unsigned_abs());
        while m < (1u64 << 20) {
            sx <<= 1;
            sy <<= 1;
            m <<= 1;
        }
        while m >= (1u64 << 22) {
            sx >>= 1;
            sy >>= 1;
            m >>= 1;
        }
        let off_x = (sy * step) >> 16;
        let off_y = (sx * step) >> 16;
        rays.push((sx, sy));
        rays.push((sx - off_x, sy + off_y));
        rays.push((sx + off_x, sy - off_y));
    }

    rays.sort_unstable_by(cmp_ray_angle);
    rays.dedup_by(|a, b| cmp_ray_angle(a, b) == Ordering::Equal);

    let mut polygon = Vec::with_capacity(rays.len());
    for (rx, ry) in rays {
        let mut best: Option<(i128, i128)> = None;
        for seg in segments {
            if let Some((t_num, d_pos)) = ray_hit_ratio(observer, rx, ry, seg) {
                let is_closer = match best {
                    None => true,
                    Some((bt, bd)) => t_num * bd < bt * d_pos,
                };
                if is_closer {
                    best = Some((t_num, d_pos));
                }
            }
        }
        if let Some((t_num, d_pos)) = best {
            let hx = (observer.x.0 as i128) + ((rx as i128) * t_num) / d_pos;
            let hy = (observer.y.0 as i128) + ((ry as i128) * t_num) / d_pos;
            polygon.push(FpVec2::new(
                Fp32(hx.clamp(i32::MIN as i128, i32::MAX as i128) as i32),
                Fp32(hy.clamp(i32::MIN as i128, i32::MAX as i128) as i32),
            ));
        }
    }
    polygon
}
