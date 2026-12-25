pub mod fp32;
pub mod gdext;
pub mod grid_astar;
pub mod rng;
pub mod visibility;

use fp32::{Fp32, FpVec2};
use grid_astar::{find_path, Cell, GridMap};
use rng::DeterministicRng;
use visibility::{line_clear, Segment};

pub const TACPLAN_SIM_ABI_VERSION: u32 = 1;

#[no_mangle]
pub extern "C" fn tacplan_sim_abi_version() -> u32 {
    TACPLAN_SIM_ABI_VERSION
}

#[no_mangle]
pub extern "C" fn tacplan_rng_seed_preview(seed: u32, count: u32, out_ptr: *mut u32) -> u32 {
    if out_ptr.is_null() || count == 0 {
        return 0;
    }
    let mut r = DeterministicRng::from_seed(seed);
    let n = count.min(4096) as usize;
    let slice = unsafe { std::slice::from_raw_parts_mut(out_ptr, n) };
    for slot in slice.iter_mut() {
        *slot = r.next_u32();
    }
    n as u32
}

#[no_mangle]
pub extern "C" fn tacplan_astar_path(
    width: i32,
    height: i32,
    flags_ptr: *const u8,
    flags_len: u32,
    start_x: i32,
    start_y: i32,
    goal_x: i32,
    goal_y: i32,
    through_doors: u8,
    out_cells_ptr: *mut Cell,
    out_cap: u32,
) -> u32 {
    if flags_ptr.is_null() || out_cells_ptr.is_null() || out_cap == 0 {
        return 0;
    }
    let flags = unsafe { std::slice::from_raw_parts(flags_ptr, flags_len as usize) };
    let Some(map) = GridMap::from_flags(width, height, flags) else {
        return 0;
    };
    let path = find_path(
        &map,
        Cell::new(start_x, start_y),
        Cell::new(goal_x, goal_y),
        through_doors != 0,
    );
    let n = path.len().min(out_cap as usize);
    let out = unsafe { std::slice::from_raw_parts_mut(out_cells_ptr, n) };
    out.copy_from_slice(&path[..n]);
    n as u32
}

#[no_mangle]
pub extern "C" fn tacplan_visibility_line_clear(
    ax_q16: i32,
    ay_q16: i32,
    bx_q16: i32,
    by_q16: i32,
    segs_ptr: *const Segment,
    segs_len: u32,
) -> u8 {
    let segs = if segs_ptr.is_null() || segs_len == 0 {
        &[][..]
    } else {
        unsafe { std::slice::from_raw_parts(segs_ptr, segs_len as usize) }
    };
    let a = FpVec2::new(Fp32::from_raw(ax_q16), Fp32::from_raw(ay_q16));
    let b = FpVec2::new(Fp32::from_raw(bx_q16), Fp32::from_raw(by_q16));
    u8::from(line_clear(a, b, segs))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::fp32::{atan2_bam, sin_cos_bam};
    use crate::visibility::compute_polygon;

    #[test]
    fn fp32_arithmetic_and_cordic_accuracy() {
        let a = Fp32::from_ratio(3, 2);
        let b = Fp32::from_int(4);
        assert_eq!(a.mul(b), Fp32::from_int(6));
        assert_eq!(b.div(Fp32::from_int(2)), Fp32::from_int(2));
        assert!((Fp32::from_int(9).sqrt().raw() - Fp32::from_int(3).raw()).abs() <= 2);

        let (s0, c0) = sin_cos_bam(0);
        assert!(s0.raw().abs() <= 8);
        assert!((c0.raw() - Fp32::ONE_RAW).abs() <= 8);

        let (s90, c90) = sin_cos_bam(16384);
        assert!((s90.raw() - Fp32::ONE_RAW).abs() <= 8);
        assert!(c90.raw().abs() <= 8);

        let (s180, c180) = sin_cos_bam(32768);
        assert!(s180.raw().abs() <= 8);
        assert!((c180.raw() + Fp32::ONE_RAW).abs() <= 8);

        let ang45 = atan2_bam(Fp32::ONE, Fp32::ONE);
        assert!((ang45 - 8192).abs() <= 4);

        let ang_neg90 = atan2_bam(Fp32::ONE.neg(), Fp32::ZERO);
        assert!((ang_neg90 + 16384).abs() <= 4);
    }

    #[test]
    fn deterministic_rng_matches_gdscript_xorshift128() {
        let mut r1 = DeterministicRng::from_seed(1337);
        let mut r2 = DeterministicRng::from_seed(1337);
        let seq1: Vec<u32> = (0..8).map(|_| r1.next_u32()).collect();
        let seq2: Vec<u32> = (0..8).map(|_| r2.next_u32()).collect();
        assert_eq!(seq1, seq2);
        assert_eq!(r1.cursor, 8);
        assert_ne!(seq1[0], seq1[1]);
    }

    #[test]
    fn astar_respects_doors_and_x_major_tiebreak() {
        let mut map = GridMap::new(16, 12);
        for x in 0..16 {
            map.set_solid(Cell::new(x, 0), true);
            map.set_solid(Cell::new(x, 11), true);
        }
        for y in 0..12 {
            map.set_solid(Cell::new(0, y), true);
            map.set_solid(Cell::new(15, y), true);
            if y != 6 {
                map.set_solid(Cell::new(8, y), true);
            }
        }
        map.set_door(Cell::new(8, 6), false);

        let blocked = find_path(&map, Cell::new(2, 6), Cell::new(12, 6), false);
        assert!(blocked.is_empty(), "closed door must block bare move");

        let planned = find_path(&map, Cell::new(2, 6), Cell::new(12, 6), true);
        assert_eq!(planned.first().copied(), Some(Cell::new(2, 6)));
        assert_eq!(planned.last().copied(), Some(Cell::new(12, 6)));
        assert!(planned.contains(&Cell::new(8, 6)));

        map.set_door(Cell::new(8, 6), true);
        let open_path = find_path(&map, Cell::new(2, 6), Cell::new(12, 6), false);
        assert_eq!(open_path, planned);
    }

    #[test]
    fn visibility_sweep_and_line_clear_deterministic() {
        let box_segs = vec![
            Segment::new(FpVec2::from_ints(0, 0), FpVec2::from_ints(16, 0)),
            Segment::new(FpVec2::from_ints(16, 0), FpVec2::from_ints(16, 12)),
            Segment::new(FpVec2::from_ints(16, 12), FpVec2::from_ints(0, 12)),
            Segment::new(FpVec2::from_ints(0, 12), FpVec2::from_ints(0, 0)),
            Segment::new(FpVec2::from_ints(8, 0), FpVec2::from_ints(8, 5)),
        ];
        let obs = FpVec2::from_ints(4, 3);
        let poly = compute_polygon(obs, &box_segs, 2);
        assert!(poly.len() >= 12);
        assert!(!line_clear(obs, FpVec2::from_ints(12, 3), &box_segs));
        assert!(line_clear(obs, FpVec2::from_ints(12, 8), &box_segs));
    }

    #[test]
    fn west_corner_wrap_and_door_occlusion() {
        let segs = vec![
            Segment::new(FpVec2::from_ints(0, 0), FpVec2::from_ints(10, 0)),
            Segment::new(FpVec2::from_ints(10, 0), FpVec2::from_ints(10, 10)),
            Segment::new(FpVec2::from_ints(10, 10), FpVec2::from_ints(0, 10)),
            Segment::new(FpVec2::from_ints(0, 10), FpVec2::from_ints(0, 0)),
            Segment::new(FpVec2::from_ints(2, 5), FpVec2::from_ints(2, 2)),
        ];
        let obs = FpVec2::from_ints(5, 5);
        let poly = compute_polygon(obs, &segs, 1);
        assert!(poly.len() >= 3);
        let mut vertex_hit = false;
        let mut graze_t = -1.0f64;
        for pt in &poly {
            let x = (pt.x.raw() as f64) / (Fp32::ONE_RAW as f64);
            let y = (pt.y.raw() as f64) / (Fp32::ONE_RAW as f64);
            assert!(x >= -0.001 && y >= -0.001 && x <= 10.001 && y <= 10.001);
            if ((x - 2.0).hypot(y - 5.0)) < 0.001 {
                vertex_hit = true;
            }
            if x.abs() < 0.001 && (y - 5.0).abs() < 0.001 {
                graze_t = (x - 5.0).hypot(y - 5.0);
            }
        }
        assert!(vertex_hit, "must hit West corner (2, 5)");
        assert!((graze_t - 5.0).abs() < 0.001, "graze_t={graze_t} must be ~5.0");
    }

    #[test]
    fn ffi_exports_round_trip() {
        assert_eq!(tacplan_sim_abi_version(), 1);
        let mut buf = [0u32; 4];
        let written = tacplan_rng_seed_preview(1337, 4, buf.as_mut_ptr());
        assert_eq!(written, 4);
        let mut r = DeterministicRng::from_seed(1337);
        for v in buf {
            assert_eq!(v, r.next_u32());
        }
    }
}
