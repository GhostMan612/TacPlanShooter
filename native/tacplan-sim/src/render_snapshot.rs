// ============================================================
// As Above, So Below. As Within, So Without.
// The Future Dictates the Past and the Past is Always Present.
// ============================================================
// Flat POD RenderSnapshot packer (CP-124): zero-Dictionary-boxing per-frame
// actor snapshot crossing the GDExtension boundary as a PackedInt32Array.

use crate::fp32::FULL_CIRCLE_DEG_Q16;

pub const RENDER_STRIDE: usize = 8;

pub const KIND_OPERATIVE: i32 = 0;
pub const KIND_ENEMY: i32 = 1;
pub const KIND_HOSTAGE: i32 = 2;
pub const KIND_DRONE: i32 = 3;

pub const FLAG_ALIVE: i32 = 1 << 0;
pub const FLAG_DONE: i32 = 1 << 1;
pub const FLAG_HALTED: i32 = 1 << 2;
pub const FLAG_BLOCKED: i32 = 1 << 3;
pub const FLAG_EXTRACTED: i32 = 1 << 4;
pub const FLAG_WOUNDED: i32 = 1 << 5;
pub const FLAG_FOG_ORIGIN: i32 = 1 << 6;
pub const FLAG_LEAD_FOCUS: i32 = 1 << 7;

pub fn pack_render_snapshot(raw: &[i32], active_floor: i32, local_faction: i32) -> Vec<i32> {
    let count = raw.len() / RENDER_STRIDE;
    let mut out = Vec::with_capacity(count * RENDER_STRIDE);
    let mut lead_assigned = false;
    for i in 0..count {
        let base = i * RENDER_STRIDE;
        let kind = raw[base];
        let id = raw[base + 1];
        let faction = raw[base + 2];
        let floor = raw[base + 3];
        let px_q16 = raw[base + 4];
        let py_q16 = raw[base + 5];
        let raw_facing = raw[base + 6] as i64;
        let norm_facing = (((raw_facing % FULL_CIRCLE_DEG_Q16) + FULL_CIRCLE_DEG_Q16)
            % FULL_CIRCLE_DEG_Q16) as i32;
        let mut flags = raw[base + 7] & !(FLAG_FOG_ORIGIN | FLAG_LEAD_FOCUS);
        let alive = (flags & FLAG_ALIVE) != 0;
        if kind == KIND_OPERATIVE && alive && faction == local_faction && floor == active_floor {
            flags |= FLAG_FOG_ORIGIN;
            if !lead_assigned {
                flags |= FLAG_LEAD_FOCUS;
                lead_assigned = true;
            }
        } else if kind == KIND_DRONE && alive && faction == local_faction && active_floor == 0 {
            flags |= FLAG_FOG_ORIGIN;
        }
        out.push(kind);
        out.push(id);
        out.push(faction);
        out.push(floor);
        out.push(px_q16);
        out.push(py_q16);
        out.push(norm_facing);
        out.push(flags);
    }
    out
}
