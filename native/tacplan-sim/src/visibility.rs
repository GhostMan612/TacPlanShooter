use crate::fp32::{atan2_bam, sin_cos_bam, Fp32, FpVec2};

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
    let u_tol = (det_pos >> 16).max(1);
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

pub fn compute_polygon(observer: FpVec2, segments: &[Segment], eps_bam: i16) -> Vec<FpVec2> {
    let eps = eps_bam.max(1);
    let mut verts: Vec<(i32, i32)> = Vec::with_capacity(segments.len() * 2);
    for seg in segments {
        verts.push((seg.a.x.0, seg.a.y.0));
        verts.push((seg.b.x.0, seg.b.y.0));
    }
    verts.sort_unstable();
    verts.dedup();

    let mut rays: Vec<i16> = Vec::with_capacity(verts.len() * 3);
    for (vx, vy) in verts {
        let d = FpVec2::new(Fp32(vx - observer.x.0), Fp32(vy - observer.y.0));
        if d.len_sq_q16() < 16 {
            continue;
        }
        let ang = atan2_bam(d.y, d.x);
        rays.push(ang);
        rays.push(ang.wrapping_add(eps));
        rays.push(ang.wrapping_sub(eps));
    }
    rays.sort_unstable();
    rays.dedup();

    let mut polygon = Vec::with_capacity(rays.len());
    for ang in rays {
        let (sin_a, cos_a) = sin_cos_bam(ang as u16);
        let dir = FpVec2::new(cos_a, sin_a);
        let mut best: Option<Fp32> = None;
        for seg in segments {
            if let Some(t) = ray_hit_t(observer, dir, seg.a, seg.b) {
                if best.map_or(true, |cur| t.0 < cur.0) {
                    best = Some(t);
                }
            }
        }
        if let Some(t) = best {
            polygon.push(observer.add(dir.scale(t)));
        }
    }
    polygon
}
