// ============================================================
// As Above, So Below. As Within, So Without.
// The Future Dictates the Past and the Past is Always Present.
// ============================================================
// Zero-crate Raw-C Godot 4.8 GDExtension bridge exposing TacPlanNativeSim.
// Targets 64-bit float_64 ABI (Windows x86_64, Linux x86_64, Android arm64-v8a).

use std::ffi::{c_char, c_void, CStr};
use std::ptr;
use std::sync::OnceLock;

use crate::fp32::{
    cone_check_q16, sin_cos_deg_q16, step_toward_q16, vec_metrics_q16, Fp32, FpVec2,
};
use crate::grid_astar::{find_path, Cell, GridMap};
use crate::render_snapshot::pack_render_snapshot;
use crate::rng::DeterministicRng;
use crate::visibility::{compute_polygon, line_clear, Segment};
use crate::TACPLAN_SIM_ABI_VERSION;

const VARIANT_TYPE_BOOL: i32 = 1;
const VARIANT_TYPE_INT: i32 = 2;
const VARIANT_TYPE_VECTOR2: i32 = 5;
const VARIANT_TYPE_VECTOR2I: i32 = 6;
const VARIANT_TYPE_STRING_NAME: i32 = 21;
const VARIANT_TYPE_PACKED_BYTE_ARRAY: i32 = 29;
const VARIANT_TYPE_PACKED_INT32_ARRAY: i32 = 30;
const VARIANT_TYPE_PACKED_INT64_ARRAY: i32 = 31;
const VARIANT_TYPE_PACKED_FLOAT32_ARRAY: i32 = 32;
const VARIANT_TYPE_PACKED_VECTOR2_ARRAY: i32 = 35;

const INIT_LEVEL_SCENE: i32 = 2;
const METHOD_FLAG_NORMAL: u32 = 1;
const CALL_OK: i32 = 0;
const CALL_ERR_TOO_FEW_ARGS: i32 = 4;

const HASH_PACKED_SIZE: i64 = 3173160232;
const HASH_PACKED_RESIZE: i64 = 848867239;

type GetProcAddressFn = unsafe extern "C" fn(*const c_char) -> *const c_void;
type StringNameNewLatin1Fn = unsafe extern "C" fn(*mut c_void, *const c_char, u8);
type StringNewLatin1Fn = unsafe extern "C" fn(*mut c_void, *const c_char);
type PtrConstructorFn = unsafe extern "C" fn(*mut c_void, *const *const c_void);
type PtrDestructorFn = unsafe extern "C" fn(*mut c_void);
type PtrBuiltinMethodFn = unsafe extern "C" fn(*mut c_void, *const *const c_void, *mut c_void, i32);
type VariantFromTypeFn = unsafe extern "C" fn(*mut c_void, *mut c_void);
type TypeFromVariantFn = unsafe extern "C" fn(*mut c_void, *mut c_void);
type GetPtrConstructorFn = unsafe extern "C" fn(i32, i32) -> PtrConstructorFn;
type GetPtrDestructorFn = unsafe extern "C" fn(i32) -> PtrDestructorFn;
type GetPtrBuiltinMethodFn = unsafe extern "C" fn(i32, *const c_void, i64) -> PtrBuiltinMethodFn;
type GetVariantFromTypeFn = unsafe extern "C" fn(i32) -> VariantFromTypeFn;
type GetVariantToTypeFn = unsafe extern "C" fn(i32) -> TypeFromVariantFn;

type PackedByteIdxConstFn = unsafe extern "C" fn(*const c_void, i64) -> *const u8;
type PackedInt32IdxFn = unsafe extern "C" fn(*mut c_void, i64) -> *mut i32;
type PackedInt32IdxConstFn = unsafe extern "C" fn(*const c_void, i64) -> *const i32;
type PackedInt64IdxFn = unsafe extern "C" fn(*mut c_void, i64) -> *mut i64;
type PackedFloat32IdxConstFn = unsafe extern "C" fn(*const c_void, i64) -> *const f32;
type PackedVec2IdxFn = unsafe extern "C" fn(*mut c_void, i64) -> *mut GdVec2;

type ConstructObjectFn = unsafe extern "C" fn(*const c_void) -> *mut c_void;
type ObjectSetInstanceFn = unsafe extern "C" fn(*mut c_void, *const c_void, *mut c_void);
type RegisterClassFn =
    unsafe extern "C" fn(*mut c_void, *const c_void, *const c_void, *const ClassCreationInfo);
type RegisterMethodFn = unsafe extern "C" fn(*mut c_void, *const c_void, *const ClassMethodInfo);
type UnregisterClassFn = unsafe extern "C" fn(*mut c_void, *const c_void);

#[repr(C)]
pub struct GDExtensionInitialization {
    pub minimum_initialization_level: i32,
    pub userdata: *mut c_void,
    pub initialize: Option<unsafe extern "C" fn(*mut c_void, i32)>,
    pub deinitialize: Option<unsafe extern "C" fn(*mut c_void, i32)>,
}

#[repr(C)]
struct CallError {
    error: i32,
    argument: i32,
    expected: i32,
}

#[repr(C)]
struct PropertyInfo {
    var_type: i32,
    name: *mut c_void,
    class_name: *mut c_void,
    hint: u32,
    hint_string: *mut c_void,
    usage: u32,
}

#[repr(C)]
struct ClassCreationInfo {
    is_virtual: u8,
    is_abstract: u8,
    is_exposed: u8,
    is_runtime: u8,
    icon_path: *const c_void,
    set_func: *const c_void,
    get_func: *const c_void,
    get_property_list_func: *const c_void,
    free_property_list_func: *const c_void,
    property_can_revert_func: *const c_void,
    property_get_revert_func: *const c_void,
    validate_property_func: *const c_void,
    notification_func: *const c_void,
    to_string_func: *const c_void,
    reference_func: *const c_void,
    unreference_func: *const c_void,
    create_instance_func: Option<unsafe extern "C" fn(*mut c_void, u8) -> *mut c_void>,
    free_instance_func: Option<unsafe extern "C" fn(*mut c_void, *mut c_void)>,
    recreate_instance_func: *const c_void,
    get_virtual_func: *const c_void,
    get_virtual_call_data_func: *const c_void,
    call_virtual_with_data_func: *const c_void,
    class_userdata: *mut c_void,
}

type MethodCallFn = unsafe extern "C" fn(
    *mut c_void,
    *mut c_void,
    *const *const c_void,
    i64,
    *mut c_void,
    *mut CallError,
);
type MethodPtrCallFn =
    unsafe extern "C" fn(*mut c_void, *mut c_void, *const *const c_void, *mut c_void);

#[repr(C)]
struct ClassMethodInfo {
    name: *mut c_void,
    method_userdata: *mut c_void,
    call_func: Option<MethodCallFn>,
    ptrcall_func: Option<MethodPtrCallFn>,
    method_flags: u32,
    has_return_value: u8,
    return_value_info: *mut PropertyInfo,
    return_value_metadata: i32,
    argument_count: u32,
    arguments_info: *mut PropertyInfo,
    arguments_metadata: *mut i32,
    default_argument_count: u32,
    default_arguments: *mut *mut c_void,
}

#[repr(C)]
#[derive(Copy, Clone, Default)]
struct GdVec2 {
    x: f32,
    y: f32,
}

#[repr(C)]
#[derive(Copy, Clone, Default)]
struct GdVec2i {
    x: i32,
    y: i32,
}

#[repr(C)]
#[derive(Copy, Clone, Default)]
struct GdStringName([usize; 1]);

#[repr(C)]
#[derive(Copy, Clone, Default)]
struct GdString([usize; 1]);

#[repr(C)]
#[derive(Copy, Clone, Default)]
struct GdPackedArray([usize; 2]);

struct GdApi {
    library: usize,
    sn_new: StringNameNewLatin1Fn,
    str_new: StringNewLatin1Fn,
    sn_destroy: PtrDestructorFn,
    str_destroy: PtrDestructorFn,
    pba_destroy: PtrDestructorFn,
    pi32_ctor: PtrConstructorFn,
    pi32_destroy: PtrDestructorFn,
    pi64_ctor: PtrConstructorFn,
    pi64_destroy: PtrDestructorFn,
    pf32_destroy: PtrDestructorFn,
    pv2_ctor: PtrConstructorFn,
    pv2_destroy: PtrDestructorFn,
    pba_size: PtrBuiltinMethodFn,
    pi32_size: PtrBuiltinMethodFn,
    pf32_size: PtrBuiltinMethodFn,
    pi32_resize: PtrBuiltinMethodFn,
    pi64_resize: PtrBuiltinMethodFn,
    pv2_resize: PtrBuiltinMethodFn,
    pba_idx_const: PackedByteIdxConstFn,
    pi32_idx: PackedInt32IdxFn,
    pi32_idx_const: PackedInt32IdxConstFn,
    pi64_idx: PackedInt64IdxFn,
    pf32_idx_const: PackedFloat32IdxConstFn,
    pv2_idx: PackedVec2IdxFn,
    var_from_bool: VariantFromTypeFn,
    var_to_bool: TypeFromVariantFn,
    var_from_int: VariantFromTypeFn,
    var_to_int: TypeFromVariantFn,
    var_to_vec2: TypeFromVariantFn,
    var_to_vec2i: TypeFromVariantFn,
    var_to_pba: TypeFromVariantFn,
    var_from_pi32: VariantFromTypeFn,
    var_to_pi32: TypeFromVariantFn,
    var_from_pi64: VariantFromTypeFn,
    var_to_pf32: TypeFromVariantFn,
    var_from_pv2: VariantFromTypeFn,
    construct_object: ConstructObjectFn,
    object_set_instance: ObjectSetInstanceFn,
    register_class: RegisterClassFn,
    register_method: RegisterMethodFn,
    unregister_class: UnregisterClassFn,
    class_sn: GdStringName,
    parent_sn: GdStringName,
}

unsafe impl Sync for GdApi {}
unsafe impl Send for GdApi {}

static API: OnceLock<GdApi> = OnceLock::new();

#[inline]
unsafe fn load_proc<T: Copy>(get_proc: GetProcAddressFn, name: &CStr) -> Option<T> {
    let p = get_proc(name.as_ptr());
    if p.is_null() {
        None
    } else {
        Some(std::mem::transmute_copy(&p))
    }
}

#[inline]
unsafe fn make_sn(sn_new: StringNameNewLatin1Fn, s: &CStr) -> GdStringName {
    let mut sn = GdStringName::default();
    sn_new(&mut sn as *mut _ as *mut c_void, s.as_ptr(), 0);
    sn
}

#[inline]
unsafe fn make_str(str_new: StringNewLatin1Fn, s: &CStr) -> GdString {
    let mut gs = GdString::default();
    str_new(&mut gs as *mut _ as *mut c_void, s.as_ptr());
    gs
}

#[inline]
fn f32_to_fp32(v: f32) -> Fp32 {
    let scaled = (v as f64) * (Fp32::ONE_RAW as f64);
    Fp32::from_raw(scaled.round().clamp(i32::MIN as f64, i32::MAX as f64) as i32)
}

#[inline]
fn fp32_to_f32(v: Fp32) -> f32 {
    (v.raw() as f32) / (Fp32::ONE_RAW as f32)
}

unsafe fn read_pba(api: &GdApi, arr: &mut GdPackedArray) -> Vec<u8> {
    let mut len: i64 = 0;
    (api.pba_size)(
        arr as *mut _ as *mut c_void,
        ptr::null(),
        &mut len as *mut _ as *mut c_void,
        0,
    );
    if len <= 0 {
        return Vec::new();
    }
    let ptr0 = (api.pba_idx_const)(arr as *const _ as *const c_void, 0);
    if ptr0.is_null() {
        return Vec::new();
    }
    std::slice::from_raw_parts(ptr0, len as usize).to_vec()
}

unsafe fn read_pi32(api: &GdApi, arr: &mut GdPackedArray) -> Vec<i32> {
    let mut len: i64 = 0;
    (api.pi32_size)(
        arr as *mut _ as *mut c_void,
        ptr::null(),
        &mut len as *mut _ as *mut c_void,
        0,
    );
    if len <= 0 {
        return Vec::new();
    }
    let ptr0 = (api.pi32_idx_const)(arr as *const _ as *const c_void, 0);
    if ptr0.is_null() {
        return Vec::new();
    }
    std::slice::from_raw_parts(ptr0, len as usize).to_vec()
}

unsafe fn read_segments(api: &GdApi, arr: &mut GdPackedArray) -> Vec<Segment> {
    let mut len: i64 = 0;
    (api.pf32_size)(
        arr as *mut _ as *mut c_void,
        ptr::null(),
        &mut len as *mut _ as *mut c_void,
        0,
    );
    if len < 4 {
        return Vec::new();
    }
    let ptr0 = (api.pf32_idx_const)(arr as *const _ as *const c_void, 0);
    if ptr0.is_null() {
        return Vec::new();
    }
    let floats = std::slice::from_raw_parts(ptr0, len as usize);
    let count = floats.len() / 4;
    let mut segs = Vec::with_capacity(count);
    for i in 0..count {
        let base = i * 4;
        segs.push(Segment::new(
            FpVec2::new(f32_to_fp32(floats[base]), f32_to_fp32(floats[base + 1])),
            FpVec2::new(
                f32_to_fp32(floats[base + 2]),
                f32_to_fp32(floats[base + 3]),
            ),
        ));
    }
    segs
}

unsafe fn write_pi64(api: &GdApi, values: &[i64]) -> GdPackedArray {
    let mut arr = GdPackedArray::default();
    (api.pi64_ctor)(&mut arr as *mut _ as *mut c_void, ptr::null());
    if !values.is_empty() {
        let new_len = values.len() as i64;
        let args: [*const c_void; 1] = [&new_len as *const _ as *const c_void];
        let mut ret: i64 = 0;
        (api.pi64_resize)(
            &mut arr as *mut _ as *mut c_void,
            args.as_ptr(),
            &mut ret as *mut _ as *mut c_void,
            1,
        );
        let ptr0 = (api.pi64_idx)(&mut arr as *mut _ as *mut c_void, 0);
        if !ptr0.is_null() {
            std::slice::from_raw_parts_mut(ptr0, values.len()).copy_from_slice(values);
        }
    }
    arr
}

unsafe fn write_pi32(api: &GdApi, values: &[i32]) -> GdPackedArray {
    let mut arr = GdPackedArray::default();
    (api.pi32_ctor)(&mut arr as *mut _ as *mut c_void, ptr::null());
    if !values.is_empty() {
        let new_len = values.len() as i64;
        let args: [*const c_void; 1] = [&new_len as *const _ as *const c_void];
        let mut ret: i64 = 0;
        (api.pi32_resize)(
            &mut arr as *mut _ as *mut c_void,
            args.as_ptr(),
            &mut ret as *mut _ as *mut c_void,
            1,
        );
        let ptr0 = (api.pi32_idx)(&mut arr as *mut _ as *mut c_void, 0);
        if !ptr0.is_null() {
            std::slice::from_raw_parts_mut(ptr0, values.len()).copy_from_slice(values);
        }
    }
    arr
}

unsafe fn write_pv2(api: &GdApi, points: &[FpVec2]) -> GdPackedArray {
    let mut arr = GdPackedArray::default();
    (api.pv2_ctor)(&mut arr as *mut _ as *mut c_void, ptr::null());
    if !points.is_empty() {
        let new_len = points.len() as i64;
        let args: [*const c_void; 1] = [&new_len as *const _ as *const c_void];
        let mut ret: i64 = 0;
        (api.pv2_resize)(
            &mut arr as *mut _ as *mut c_void,
            args.as_ptr(),
            &mut ret as *mut _ as *mut c_void,
            1,
        );
        let ptr0 = (api.pv2_idx)(&mut arr as *mut _ as *mut c_void, 0);
        if !ptr0.is_null() {
            let out = std::slice::from_raw_parts_mut(ptr0, points.len());
            for (slot, pt) in out.iter_mut().zip(points.iter()) {
                *slot = GdVec2 {
                    x: fp32_to_f32(pt.x),
                    y: fp32_to_f32(pt.y),
                };
            }
        }
    }
    arr
}

// --- Instance lifecycle ---

unsafe extern "C" fn create_instance(_userdata: *mut c_void, _notify_postinit: u8) -> *mut c_void {
    let Some(api) = API.get() else {
        return ptr::null_mut();
    };
    let obj = (api.construct_object)(&api.parent_sn as *const _ as *const c_void);
    if obj.is_null() {
        return ptr::null_mut();
    }
    let inst = Box::into_raw(Box::new(0u64)) as *mut c_void;
    (api.object_set_instance)(obj, &api.class_sn as *const _ as *const c_void, inst);
    obj
}

unsafe extern "C" fn free_instance(_userdata: *mut c_void, instance: *mut c_void) {
    if !instance.is_null() {
        let _ = Box::from_raw(instance as *mut u64);
    }
}

// --- Method 1: abi_version() -> int ---

unsafe extern "C" fn call_abi_version(
    _ud: *mut c_void,
    _inst: *mut c_void,
    _args: *const *const c_void,
    _argc: i64,
    r_ret: *mut c_void,
    r_err: *mut CallError,
) {
    let api = API.get().unwrap();
    let mut val = TACPLAN_SIM_ABI_VERSION as i64;
    (api.var_from_int)(r_ret, &mut val as *mut _ as *mut c_void);
    (*r_err).error = CALL_OK;
}

unsafe extern "C" fn ptrcall_abi_version(
    _ud: *mut c_void,
    _inst: *mut c_void,
    _args: *const *const c_void,
    r_ret: *mut c_void,
) {
    *(r_ret as *mut i64) = TACPLAN_SIM_ABI_VERSION as i64;
}

// --- Method 2: rng_preview(seed_id: int, count: int) -> PackedInt64Array ---

fn compute_rng_preview(seed_id: i64, count: i64) -> Vec<i64> {
    let n = count.clamp(0, 65536) as usize;
    let mut rng = DeterministicRng::from_seed((seed_id as u64 & 0xFFFF_FFFF) as u32);
    let mut out = Vec::with_capacity(n);
    for _ in 0..n {
        out.push(rng.next_u32() as i64);
    }
    out
}

unsafe extern "C" fn call_rng_preview(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    argc: i64,
    r_ret: *mut c_void,
    r_err: *mut CallError,
) {
    if argc < 2 {
        (*r_err).error = CALL_ERR_TOO_FEW_ARGS;
        return;
    }
    let api = API.get().unwrap();
    let mut seed_id: i64 = 0;
    let mut count: i64 = 0;
    (api.var_to_int)(&mut seed_id as *mut _ as *mut c_void, *args.add(0) as *mut c_void);
    (api.var_to_int)(&mut count as *mut _ as *mut c_void, *args.add(1) as *mut c_void);
    let out = compute_rng_preview(seed_id, count);
    let mut arr = write_pi64(api, &out);
    (api.var_from_pi64)(r_ret, &mut arr as *mut _ as *mut c_void);
    (api.pi64_destroy)(&mut arr as *mut _ as *mut c_void);
    (*r_err).error = CALL_OK;
}

unsafe extern "C" fn ptrcall_rng_preview(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    r_ret: *mut c_void,
) {
    let api = API.get().unwrap();
    let seed_id = *(*args.add(0) as *const i64);
    let count = *(*args.add(1) as *const i64);
    let out = compute_rng_preview(seed_id, count);
    let arr = write_pi64(api, &out);
    *(r_ret as *mut GdPackedArray) = arr;
}

// --- Method 3: rng_step_batch(x, y, z, w, cursor, count) -> PackedInt64Array ---

fn compute_rng_batch(x: i64, y: i64, z: i64, w: i64, cursor: i64, count: i64) -> Vec<i64> {
    let n = count.clamp(0, 65536) as usize;
    let mut rng = DeterministicRng::from_state(
        (x as u64 & 0xFFFF_FFFF) as u32,
        (y as u64 & 0xFFFF_FFFF) as u32,
        (z as u64 & 0xFFFF_FFFF) as u32,
        (w as u64 & 0xFFFF_FFFF) as u32,
        (cursor.max(0) as u64 & 0xFFFF_FFFF) as u32,
    );
    let mut out = Vec::with_capacity(n + 5);
    for _ in 0..n {
        out.push(rng.next_u32() as i64);
    }
    out.push(rng.x as i64);
    out.push(rng.y as i64);
    out.push(rng.z as i64);
    out.push(rng.w as i64);
    out.push(rng.cursor as i64);
    out
}

unsafe extern "C" fn call_rng_step_batch(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    argc: i64,
    r_ret: *mut c_void,
    r_err: *mut CallError,
) {
    if argc < 6 {
        (*r_err).error = CALL_ERR_TOO_FEW_ARGS;
        return;
    }
    let api = API.get().unwrap();
    let mut v = [0i64; 6];
    for i in 0..6 {
        (api.var_to_int)(&mut v[i] as *mut _ as *mut c_void, *args.add(i) as *mut c_void);
    }
    let out = compute_rng_batch(v[0], v[1], v[2], v[3], v[4], v[5]);
    let mut arr = write_pi64(api, &out);
    (api.var_from_pi64)(r_ret, &mut arr as *mut _ as *mut c_void);
    (api.pi64_destroy)(&mut arr as *mut _ as *mut c_void);
    (*r_err).error = CALL_OK;
}

unsafe extern "C" fn ptrcall_rng_step_batch(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    r_ret: *mut c_void,
) {
    let api = API.get().unwrap();
    let out = compute_rng_batch(
        *(*args.add(0) as *const i64),
        *(*args.add(1) as *const i64),
        *(*args.add(2) as *const i64),
        *(*args.add(3) as *const i64),
        *(*args.add(4) as *const i64),
        *(*args.add(5) as *const i64),
    );
    *(r_ret as *mut GdPackedArray) = write_pi64(api, &out);
}

// --- Method 4: astar_find_path(width, height, flags, start, goal, through_doors) -> PackedInt32Array ---

fn compute_astar(
    width: i32,
    height: i32,
    flags: &[u8],
    start: GdVec2i,
    goal: GdVec2i,
    through_doors: bool,
) -> Vec<i32> {
    let Some(map) = GridMap::from_flags(width, height, flags) else {
        return Vec::new();
    };
    let path = find_path(
        &map,
        Cell::new(start.x, start.y),
        Cell::new(goal.x, goal.y),
        through_doors,
    );
    let mut flat = Vec::with_capacity(path.len() * 2);
    for c in path {
        flat.push(c.x);
        flat.push(c.y);
    }
    flat
}

unsafe extern "C" fn call_astar_find_path(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    argc: i64,
    r_ret: *mut c_void,
    r_err: *mut CallError,
) {
    if argc < 6 {
        (*r_err).error = CALL_ERR_TOO_FEW_ARGS;
        return;
    }
    let api = API.get().unwrap();
    let mut width: i64 = 0;
    let mut height: i64 = 0;
    let mut flags_arr = GdPackedArray::default();
    let mut start = GdVec2i::default();
    let mut goal = GdVec2i::default();
    let mut through_doors: u8 = 0;
    (api.var_to_int)(&mut width as *mut _ as *mut c_void, *args.add(0) as *mut c_void);
    (api.var_to_int)(&mut height as *mut _ as *mut c_void, *args.add(1) as *mut c_void);
    (api.var_to_pba)(&mut flags_arr as *mut _ as *mut c_void, *args.add(2) as *mut c_void);
    (api.var_to_vec2i)(&mut start as *mut _ as *mut c_void, *args.add(3) as *mut c_void);
    (api.var_to_vec2i)(&mut goal as *mut _ as *mut c_void, *args.add(4) as *mut c_void);
    (api.var_to_bool)(
        &mut through_doors as *mut _ as *mut c_void,
        *args.add(5) as *mut c_void,
    );
    let flags = read_pba(api, &mut flags_arr);
    (api.pba_destroy)(&mut flags_arr as *mut _ as *mut c_void);

    let flat = compute_astar(
        width as i32,
        height as i32,
        &flags,
        start,
        goal,
        through_doors != 0,
    );
    let mut out_arr = write_pi32(api, &flat);
    (api.var_from_pi32)(r_ret, &mut out_arr as *mut _ as *mut c_void);
    (api.pi32_destroy)(&mut out_arr as *mut _ as *mut c_void);
    (*r_err).error = CALL_OK;
}

unsafe extern "C" fn ptrcall_astar_find_path(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    r_ret: *mut c_void,
) {
    let api = API.get().unwrap();
    let width = *(*args.add(0) as *const i64) as i32;
    let height = *(*args.add(1) as *const i64) as i32;
    let mut flags_arr = *(*args.add(2) as *const GdPackedArray);
    let start = *(*args.add(3) as *const GdVec2i);
    let goal = *(*args.add(4) as *const GdVec2i);
    let through_doors = *(*args.add(5) as *const u8) != 0;
    let flags = read_pba(api, &mut flags_arr);
    let flat = compute_astar(width, height, &flags, start, goal, through_doors);
    *(r_ret as *mut GdPackedArray) = write_pi32(api, &flat);
}

// --- Method 5: visibility_polygon(observer: Vector2, flat_segments: PackedFloat32Array, eps_bam: int) -> PackedVector2Array ---

unsafe extern "C" fn call_visibility_polygon(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    argc: i64,
    r_ret: *mut c_void,
    r_err: *mut CallError,
) {
    if argc < 3 {
        (*r_err).error = CALL_ERR_TOO_FEW_ARGS;
        return;
    }
    let api = API.get().unwrap();
    let mut obs = GdVec2::default();
    let mut seg_arr = GdPackedArray::default();
    let mut eps_bam: i64 = 1;
    (api.var_to_vec2)(&mut obs as *mut _ as *mut c_void, *args.add(0) as *mut c_void);
    (api.var_to_pf32)(&mut seg_arr as *mut _ as *mut c_void, *args.add(1) as *mut c_void);
    (api.var_to_int)(&mut eps_bam as *mut _ as *mut c_void, *args.add(2) as *mut c_void);
    let segs = read_segments(api, &mut seg_arr);
    (api.pf32_destroy)(&mut seg_arr as *mut _ as *mut c_void);

    let obs_fp = FpVec2::new(f32_to_fp32(obs.x), f32_to_fp32(obs.y));
    let poly = compute_polygon(obs_fp, &segs, eps_bam.clamp(1, 256) as i16);
    let mut out_arr = write_pv2(api, &poly);
    (api.var_from_pv2)(r_ret, &mut out_arr as *mut _ as *mut c_void);
    (api.pv2_destroy)(&mut out_arr as *mut _ as *mut c_void);
    (*r_err).error = CALL_OK;
}

unsafe extern "C" fn ptrcall_visibility_polygon(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    r_ret: *mut c_void,
) {
    let api = API.get().unwrap();
    let obs = *(*args.add(0) as *const GdVec2);
    let mut seg_arr = *(*args.add(1) as *const GdPackedArray);
    let eps_bam = *(*args.add(2) as *const i64);
    let segs = read_segments(api, &mut seg_arr);
    let obs_fp = FpVec2::new(f32_to_fp32(obs.x), f32_to_fp32(obs.y));
    let poly = compute_polygon(obs_fp, &segs, eps_bam.clamp(1, 256) as i16);
    *(r_ret as *mut GdPackedArray) = write_pv2(api, &poly);
}

// --- Method 6: visibility_line_clear(a: Vector2, b: Vector2, flat_segments: PackedFloat32Array) -> bool ---

unsafe extern "C" fn call_visibility_line_clear(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    argc: i64,
    r_ret: *mut c_void,
    r_err: *mut CallError,
) {
    if argc < 3 {
        (*r_err).error = CALL_ERR_TOO_FEW_ARGS;
        return;
    }
    let api = API.get().unwrap();
    let mut a = GdVec2::default();
    let mut b = GdVec2::default();
    let mut seg_arr = GdPackedArray::default();
    (api.var_to_vec2)(&mut a as *mut _ as *mut c_void, *args.add(0) as *mut c_void);
    (api.var_to_vec2)(&mut b as *mut _ as *mut c_void, *args.add(1) as *mut c_void);
    (api.var_to_pf32)(&mut seg_arr as *mut _ as *mut c_void, *args.add(2) as *mut c_void);
    let segs = read_segments(api, &mut seg_arr);
    (api.pf32_destroy)(&mut seg_arr as *mut _ as *mut c_void);

    let clear = line_clear(
        FpVec2::new(f32_to_fp32(a.x), f32_to_fp32(a.y)),
        FpVec2::new(f32_to_fp32(b.x), f32_to_fp32(b.y)),
        &segs,
    );
    let mut out_bool: u8 = u8::from(clear);
    (api.var_from_bool)(r_ret, &mut out_bool as *mut _ as *mut c_void);
    (*r_err).error = CALL_OK;
}

unsafe extern "C" fn ptrcall_visibility_line_clear(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    r_ret: *mut c_void,
) {
    let api = API.get().unwrap();
    let a = *(*args.add(0) as *const GdVec2);
    let b = *(*args.add(1) as *const GdVec2);
    let mut seg_arr = *(*args.add(2) as *const GdPackedArray);
    let segs = read_segments(api, &mut seg_arr);
    let clear = line_clear(
        FpVec2::new(f32_to_fp32(a.x), f32_to_fp32(a.y)),
        FpVec2::new(f32_to_fp32(b.x), f32_to_fp32(b.y)),
        &segs,
    );
    *(r_ret as *mut u8) = u8::from(clear);
}

// --- Method 7: fp_vec_metrics(dx_q16: int, dy_q16: int) -> PackedInt32Array ---

unsafe extern "C" fn call_fp_vec_metrics(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    argc: i64,
    r_ret: *mut c_void,
    r_err: *mut CallError,
) {
    if argc < 2 {
        (*r_err).error = CALL_ERR_TOO_FEW_ARGS;
        return;
    }
    let api = API.get().unwrap();
    let mut dx: i64 = 0;
    let mut dy: i64 = 0;
    (api.var_to_int)(&mut dx as *mut _ as *mut c_void, *args.add(0) as *mut c_void);
    (api.var_to_int)(&mut dy as *mut _ as *mut c_void, *args.add(1) as *mut c_void);
    let out = vec_metrics_q16(dx as i32, dy as i32);
    let mut arr = write_pi32(api, &out);
    (api.var_from_pi32)(r_ret, &mut arr as *mut _ as *mut c_void);
    (api.pi32_destroy)(&mut arr as *mut _ as *mut c_void);
    (*r_err).error = CALL_OK;
}

unsafe extern "C" fn ptrcall_fp_vec_metrics(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    r_ret: *mut c_void,
) {
    let api = API.get().unwrap();
    let dx = *(*args.add(0) as *const i64) as i32;
    let dy = *(*args.add(1) as *const i64) as i32;
    let out = vec_metrics_q16(dx, dy);
    *(r_ret as *mut GdPackedArray) = write_pi32(api, &out);
}

// --- Method 8: fp_sin_cos_deg(deg_q16: int) -> PackedInt32Array ---

unsafe extern "C" fn call_fp_sin_cos_deg(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    argc: i64,
    r_ret: *mut c_void,
    r_err: *mut CallError,
) {
    if argc < 1 {
        (*r_err).error = CALL_ERR_TOO_FEW_ARGS;
        return;
    }
    let api = API.get().unwrap();
    let mut deg: i64 = 0;
    (api.var_to_int)(&mut deg as *mut _ as *mut c_void, *args.add(0) as *mut c_void);
    let (s, c) = sin_cos_deg_q16(deg as i32);
    let mut arr = write_pi32(api, &[s, c]);
    (api.var_from_pi32)(r_ret, &mut arr as *mut _ as *mut c_void);
    (api.pi32_destroy)(&mut arr as *mut _ as *mut c_void);
    (*r_err).error = CALL_OK;
}

unsafe extern "C" fn ptrcall_fp_sin_cos_deg(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    r_ret: *mut c_void,
) {
    let api = API.get().unwrap();
    let deg = *(*args.add(0) as *const i64) as i32;
    let (s, c) = sin_cos_deg_q16(deg);
    *(r_ret as *mut GdPackedArray) = write_pi32(api, &[s, c]);
}

// --- Method 9: fp_step_toward(px, py, tx, ty, step) -> PackedInt32Array ---

unsafe extern "C" fn call_fp_step_toward(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    argc: i64,
    r_ret: *mut c_void,
    r_err: *mut CallError,
) {
    if argc < 5 {
        (*r_err).error = CALL_ERR_TOO_FEW_ARGS;
        return;
    }
    let api = API.get().unwrap();
    let mut v = [0i64; 5];
    for i in 0..5 {
        (api.var_to_int)(&mut v[i] as *mut _ as *mut c_void, *args.add(i) as *mut c_void);
    }
    let out = step_toward_q16(v[0] as i32, v[1] as i32, v[2] as i32, v[3] as i32, v[4] as i32);
    let mut arr = write_pi32(api, &out);
    (api.var_from_pi32)(r_ret, &mut arr as *mut _ as *mut c_void);
    (api.pi32_destroy)(&mut arr as *mut _ as *mut c_void);
    (*r_err).error = CALL_OK;
}

unsafe extern "C" fn ptrcall_fp_step_toward(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    r_ret: *mut c_void,
) {
    let api = API.get().unwrap();
    let out = step_toward_q16(
        *(*args.add(0) as *const i64) as i32,
        *(*args.add(1) as *const i64) as i32,
        *(*args.add(2) as *const i64) as i32,
        *(*args.add(3) as *const i64) as i32,
        *(*args.add(4) as *const i64) as i32,
    );
    *(r_ret as *mut GdPackedArray) = write_pi32(api, &out);
}

// --- Method 10: fp_cone_check(ox, oy, tx, ty, facing, half_limit, max_range) -> bool ---

unsafe extern "C" fn call_fp_cone_check(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    argc: i64,
    r_ret: *mut c_void,
    r_err: *mut CallError,
) {
    if argc < 7 {
        (*r_err).error = CALL_ERR_TOO_FEW_ARGS;
        return;
    }
    let api = API.get().unwrap();
    let mut v = [0i64; 7];
    for i in 0..7 {
        (api.var_to_int)(&mut v[i] as *mut _ as *mut c_void, *args.add(i) as *mut c_void);
    }
    let ok = cone_check_q16(
        v[0] as i32,
        v[1] as i32,
        v[2] as i32,
        v[3] as i32,
        v[4] as i32,
        v[5] as i32,
        v[6] as i32,
    );
    let mut out_bool: u8 = u8::from(ok);
    (api.var_from_bool)(r_ret, &mut out_bool as *mut _ as *mut c_void);
    (*r_err).error = CALL_OK;
}

unsafe extern "C" fn ptrcall_fp_cone_check(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    r_ret: *mut c_void,
) {
    let ok = cone_check_q16(
        *(*args.add(0) as *const i64) as i32,
        *(*args.add(1) as *const i64) as i32,
        *(*args.add(2) as *const i64) as i32,
        *(*args.add(3) as *const i64) as i32,
        *(*args.add(4) as *const i64) as i32,
        *(*args.add(5) as *const i64) as i32,
        *(*args.add(6) as *const i64) as i32,
    );
    *(r_ret as *mut u8) = u8::from(ok);
}

// --- Method 11: pack_render_snapshot(raw_records, active_floor, local_faction) -> PackedInt32Array ---

unsafe extern "C" fn call_pack_render_snapshot(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    argc: i64,
    r_ret: *mut c_void,
    r_err: *mut CallError,
) {
    if argc < 3 {
        (*r_err).error = CALL_ERR_TOO_FEW_ARGS;
        return;
    }
    let api = API.get().unwrap();
    let mut raw_arr = GdPackedArray::default();
    let mut active_floor: i64 = 0;
    let mut local_faction: i64 = 0;
    (api.var_to_pi32)(&mut raw_arr as *mut _ as *mut c_void, *args.add(0) as *mut c_void);
    (api.var_to_int)(
        &mut active_floor as *mut _ as *mut c_void,
        *args.add(1) as *mut c_void,
    );
    (api.var_to_int)(
        &mut local_faction as *mut _ as *mut c_void,
        *args.add(2) as *mut c_void,
    );
    let raw = read_pi32(api, &mut raw_arr);
    (api.pi32_destroy)(&mut raw_arr as *mut _ as *mut c_void);
    let packed = pack_render_snapshot(&raw, active_floor as i32, local_faction as i32);
    let mut out_arr = write_pi32(api, &packed);
    (api.var_from_pi32)(r_ret, &mut out_arr as *mut _ as *mut c_void);
    (api.pi32_destroy)(&mut out_arr as *mut _ as *mut c_void);
    (*r_err).error = CALL_OK;
}

unsafe extern "C" fn ptrcall_pack_render_snapshot(
    _ud: *mut c_void,
    _inst: *mut c_void,
    args: *const *const c_void,
    r_ret: *mut c_void,
) {
    let api = API.get().unwrap();
    let mut raw_arr = *(*args.add(0) as *const GdPackedArray);
    let active_floor = *(*args.add(1) as *const i64) as i32;
    let local_faction = *(*args.add(2) as *const i64) as i32;
    let raw = read_pi32(api, &mut raw_arr);
    let packed = pack_render_snapshot(&raw, active_floor, local_faction);
    *(r_ret as *mut GdPackedArray) = write_pi32(api, &packed);
}

// --- Method registration helper ---

unsafe fn register_method(
    api: &GdApi,
    method_name: &CStr,
    ret_type: i32,
    arg_specs: &[(&CStr, i32)],
    call_fn: MethodCallFn,
    ptrcall_fn: MethodPtrCallFn,
) {
    let mut m_sn = make_sn(api.sn_new, method_name);
    let mut empty_sn = make_sn(api.sn_new, c"");
    let mut empty_str = make_str(api.str_new, c"");

    let mut ret_info = PropertyInfo {
        var_type: ret_type,
        name: &mut empty_sn as *mut _ as *mut c_void,
        class_name: &mut empty_sn as *mut _ as *mut c_void,
        hint: 0,
        hint_string: &mut empty_str as *mut _ as *mut c_void,
        usage: 0,
    };

    let mut arg_sns: Vec<GdStringName> = arg_specs
        .iter()
        .map(|(n, _)| make_sn(api.sn_new, n))
        .collect();
    let mut arg_infos: Vec<PropertyInfo> = arg_specs
        .iter()
        .enumerate()
        .map(|(i, (_, t))| PropertyInfo {
            var_type: *t,
            name: &mut arg_sns[i] as *mut _ as *mut c_void,
            class_name: &mut empty_sn as *mut _ as *mut c_void,
            hint: 0,
            hint_string: &mut empty_str as *mut _ as *mut c_void,
            usage: 0,
        })
        .collect();
    let mut arg_meta: Vec<i32> = vec![0; arg_specs.len()];

    let info = ClassMethodInfo {
        name: &mut m_sn as *mut _ as *mut c_void,
        method_userdata: ptr::null_mut(),
        call_func: Some(call_fn),
        ptrcall_func: Some(ptrcall_fn),
        method_flags: METHOD_FLAG_NORMAL,
        has_return_value: 1,
        return_value_info: &mut ret_info,
        return_value_metadata: 0,
        argument_count: arg_specs.len() as u32,
        arguments_info: if arg_infos.is_empty() {
            ptr::null_mut()
        } else {
            arg_infos.as_mut_ptr()
        },
        arguments_metadata: if arg_meta.is_empty() {
            ptr::null_mut()
        } else {
            arg_meta.as_mut_ptr()
        },
        default_argument_count: 0,
        default_arguments: ptr::null_mut(),
    };
    (api.register_method)(
        api.library as *mut c_void,
        &api.class_sn as *const _ as *const c_void,
        &info,
    );

    for sn in &mut arg_sns {
        (api.sn_destroy)(sn as *mut _ as *mut c_void);
    }
    (api.str_destroy)(&mut empty_str as *mut _ as *mut c_void);
    (api.sn_destroy)(&mut empty_sn as *mut _ as *mut c_void);
    (api.sn_destroy)(&mut m_sn as *mut _ as *mut c_void);
}

unsafe extern "C" fn initialize_level(_userdata: *mut c_void, level: i32) {
    if level != INIT_LEVEL_SCENE {
        return;
    }
    let Some(api) = API.get() else {
        return;
    };
    let creation = ClassCreationInfo {
        is_virtual: 0,
        is_abstract: 0,
        is_exposed: 1,
        is_runtime: 0,
        icon_path: ptr::null(),
        set_func: ptr::null(),
        get_func: ptr::null(),
        get_property_list_func: ptr::null(),
        free_property_list_func: ptr::null(),
        property_can_revert_func: ptr::null(),
        property_get_revert_func: ptr::null(),
        validate_property_func: ptr::null(),
        notification_func: ptr::null(),
        to_string_func: ptr::null(),
        reference_func: ptr::null(),
        unreference_func: ptr::null(),
        create_instance_func: Some(create_instance),
        free_instance_func: Some(free_instance),
        recreate_instance_func: ptr::null(),
        get_virtual_func: ptr::null(),
        get_virtual_call_data_func: ptr::null(),
        call_virtual_with_data_func: ptr::null(),
        class_userdata: ptr::null_mut(),
    };
    (api.register_class)(
        api.library as *mut c_void,
        &api.class_sn as *const _ as *const c_void,
        &api.parent_sn as *const _ as *const c_void,
        &creation,
    );

    register_method(
        api,
        c"abi_version",
        VARIANT_TYPE_INT,
        &[],
        call_abi_version,
        ptrcall_abi_version,
    );
    register_method(
        api,
        c"rng_preview",
        VARIANT_TYPE_PACKED_INT64_ARRAY,
        &[(c"seed_id", VARIANT_TYPE_INT), (c"count", VARIANT_TYPE_INT)],
        call_rng_preview,
        ptrcall_rng_preview,
    );
    register_method(
        api,
        c"rng_step_batch",
        VARIANT_TYPE_PACKED_INT64_ARRAY,
        &[
            (c"x", VARIANT_TYPE_INT),
            (c"y", VARIANT_TYPE_INT),
            (c"z", VARIANT_TYPE_INT),
            (c"w", VARIANT_TYPE_INT),
            (c"cursor", VARIANT_TYPE_INT),
            (c"count", VARIANT_TYPE_INT),
        ],
        call_rng_step_batch,
        ptrcall_rng_step_batch,
    );
    register_method(
        api,
        c"astar_find_path",
        VARIANT_TYPE_PACKED_INT32_ARRAY,
        &[
            (c"width", VARIANT_TYPE_INT),
            (c"height", VARIANT_TYPE_INT),
            (c"flags", VARIANT_TYPE_PACKED_BYTE_ARRAY),
            (c"start", VARIANT_TYPE_VECTOR2I),
            (c"goal", VARIANT_TYPE_VECTOR2I),
            (c"through_doors", VARIANT_TYPE_BOOL),
        ],
        call_astar_find_path,
        ptrcall_astar_find_path,
    );
    register_method(
        api,
        c"visibility_polygon",
        VARIANT_TYPE_PACKED_VECTOR2_ARRAY,
        &[
            (c"observer", VARIANT_TYPE_VECTOR2),
            (c"flat_segments", VARIANT_TYPE_PACKED_FLOAT32_ARRAY),
            (c"eps_bam", VARIANT_TYPE_INT),
        ],
        call_visibility_polygon,
        ptrcall_visibility_polygon,
    );
    register_method(
        api,
        c"visibility_line_clear",
        VARIANT_TYPE_BOOL,
        &[
            (c"a", VARIANT_TYPE_VECTOR2),
            (c"b", VARIANT_TYPE_VECTOR2),
            (c"flat_segments", VARIANT_TYPE_PACKED_FLOAT32_ARRAY),
        ],
        call_visibility_line_clear,
        ptrcall_visibility_line_clear,
    );
    register_method(
        api,
        c"fp_vec_metrics",
        VARIANT_TYPE_PACKED_INT32_ARRAY,
        &[
            (c"dx_q16", VARIANT_TYPE_INT),
            (c"dy_q16", VARIANT_TYPE_INT),
        ],
        call_fp_vec_metrics,
        ptrcall_fp_vec_metrics,
    );
    register_method(
        api,
        c"fp_sin_cos_deg",
        VARIANT_TYPE_PACKED_INT32_ARRAY,
        &[(c"deg_q16", VARIANT_TYPE_INT)],
        call_fp_sin_cos_deg,
        ptrcall_fp_sin_cos_deg,
    );
    register_method(
        api,
        c"fp_step_toward",
        VARIANT_TYPE_PACKED_INT32_ARRAY,
        &[
            (c"px_q16", VARIANT_TYPE_INT),
            (c"py_q16", VARIANT_TYPE_INT),
            (c"tx_q16", VARIANT_TYPE_INT),
            (c"ty_q16", VARIANT_TYPE_INT),
            (c"step_q16", VARIANT_TYPE_INT),
        ],
        call_fp_step_toward,
        ptrcall_fp_step_toward,
    );
    register_method(
        api,
        c"fp_cone_check",
        VARIANT_TYPE_BOOL,
        &[
            (c"ox_q16", VARIANT_TYPE_INT),
            (c"oy_q16", VARIANT_TYPE_INT),
            (c"tx_q16", VARIANT_TYPE_INT),
            (c"ty_q16", VARIANT_TYPE_INT),
            (c"facing_deg_q16", VARIANT_TYPE_INT),
            (c"half_limit_deg_q16", VARIANT_TYPE_INT),
            (c"max_range_q16", VARIANT_TYPE_INT),
        ],
        call_fp_cone_check,
        ptrcall_fp_cone_check,
    );
    register_method(
        api,
        c"pack_render_snapshot",
        VARIANT_TYPE_PACKED_INT32_ARRAY,
        &[
            (c"raw_records", VARIANT_TYPE_PACKED_INT32_ARRAY),
            (c"active_floor", VARIANT_TYPE_INT),
            (c"local_faction", VARIANT_TYPE_INT),
        ],
        call_pack_render_snapshot,
        ptrcall_pack_render_snapshot,
    );
}

unsafe extern "C" fn deinitialize_level(_userdata: *mut c_void, level: i32) {
    if level != INIT_LEVEL_SCENE {
        return;
    }
    if let Some(api) = API.get() {
        (api.unregister_class)(
            api.library as *mut c_void,
            &api.class_sn as *const _ as *const c_void,
        );
    }
}

#[no_mangle]
pub unsafe extern "C" fn tacplan_gdext_init(
    get_proc_address: GetProcAddressFn,
    library: *mut c_void,
    r_initialization: *mut GDExtensionInitialization,
) -> u8 {
    if r_initialization.is_null() {
        return 0;
    }
    let Some(sn_new) = load_proc::<StringNameNewLatin1Fn>(
        get_proc_address,
        c"string_name_new_with_latin1_chars",
    ) else {
        return 0;
    };
    let Some(str_new) =
        load_proc::<StringNewLatin1Fn>(get_proc_address, c"string_new_with_latin1_chars")
    else {
        return 0;
    };
    let Some(get_ctor) =
        load_proc::<GetPtrConstructorFn>(get_proc_address, c"variant_get_ptr_constructor")
    else {
        return 0;
    };
    let Some(get_dtor) =
        load_proc::<GetPtrDestructorFn>(get_proc_address, c"variant_get_ptr_destructor")
    else {
        return 0;
    };
    let Some(get_builtin) =
        load_proc::<GetPtrBuiltinMethodFn>(get_proc_address, c"variant_get_ptr_builtin_method")
    else {
        return 0;
    };
    let Some(get_var_from) = load_proc::<GetVariantFromTypeFn>(
        get_proc_address,
        c"get_variant_from_type_constructor",
    ) else {
        return 0;
    };
    let Some(get_var_to) =
        load_proc::<GetVariantToTypeFn>(get_proc_address, c"get_variant_to_type_constructor")
    else {
        return 0;
    };
    let Some(pba_idx_const) = load_proc::<PackedByteIdxConstFn>(
        get_proc_address,
        c"packed_byte_array_operator_index_const",
    ) else {
        return 0;
    };
    let Some(pi32_idx) =
        load_proc::<PackedInt32IdxFn>(get_proc_address, c"packed_int32_array_operator_index")
    else {
        return 0;
    };
    let Some(pi32_idx_const) = load_proc::<PackedInt32IdxConstFn>(
        get_proc_address,
        c"packed_int32_array_operator_index_const",
    ) else {
        return 0;
    };
    let Some(pi64_idx) =
        load_proc::<PackedInt64IdxFn>(get_proc_address, c"packed_int64_array_operator_index")
    else {
        return 0;
    };
    let Some(pf32_idx_const) = load_proc::<PackedFloat32IdxConstFn>(
        get_proc_address,
        c"packed_float32_array_operator_index_const",
    ) else {
        return 0;
    };
    let Some(pv2_idx) =
        load_proc::<PackedVec2IdxFn>(get_proc_address, c"packed_vector2_array_operator_index")
    else {
        return 0;
    };
    let Some(object_set_instance) =
        load_proc::<ObjectSetInstanceFn>(get_proc_address, c"object_set_instance")
    else {
        return 0;
    };
    let Some(register_method) = load_proc::<RegisterMethodFn>(
        get_proc_address,
        c"classdb_register_extension_class_method",
    ) else {
        return 0;
    };
    let Some(unregister_class) =
        load_proc::<UnregisterClassFn>(get_proc_address, c"classdb_unregister_extension_class")
    else {
        return 0;
    };

    // Prefer Godot 4.7+/4.8 class6 + construct3 pair, falling back cleanly to class4 + construct2.
    let (register_class, construct_object) = match (
        load_proc::<RegisterClassFn>(get_proc_address, c"classdb_register_extension_class6"),
        load_proc::<ConstructObjectFn>(get_proc_address, c"classdb_construct_object3"),
    ) {
        (Some(rc), Some(co)) => (rc, co),
        _ => match (
            load_proc::<RegisterClassFn>(get_proc_address, c"classdb_register_extension_class4"),
            load_proc::<ConstructObjectFn>(get_proc_address, c"classdb_construct_object2"),
        ) {
            (Some(rc), Some(co)) => (rc, co),
            _ => return 0,
        },
    };

    let sn_destroy = get_dtor(VARIANT_TYPE_STRING_NAME);
    let str_destroy = get_dtor(4);
    let mut size_sn = make_sn(sn_new, c"size");
    let mut resize_sn = make_sn(sn_new, c"resize");
    let pba_size = get_builtin(
        VARIANT_TYPE_PACKED_BYTE_ARRAY,
        &size_sn as *const _ as *const c_void,
        HASH_PACKED_SIZE,
    );
    let pi32_size = get_builtin(
        VARIANT_TYPE_PACKED_INT32_ARRAY,
        &size_sn as *const _ as *const c_void,
        HASH_PACKED_SIZE,
    );
    let pf32_size = get_builtin(
        VARIANT_TYPE_PACKED_FLOAT32_ARRAY,
        &size_sn as *const _ as *const c_void,
        HASH_PACKED_SIZE,
    );
    let pi32_resize = get_builtin(
        VARIANT_TYPE_PACKED_INT32_ARRAY,
        &resize_sn as *const _ as *const c_void,
        HASH_PACKED_RESIZE,
    );
    let pi64_resize = get_builtin(
        VARIANT_TYPE_PACKED_INT64_ARRAY,
        &resize_sn as *const _ as *const c_void,
        HASH_PACKED_RESIZE,
    );
    let pv2_resize = get_builtin(
        VARIANT_TYPE_PACKED_VECTOR2_ARRAY,
        &resize_sn as *const _ as *const c_void,
        HASH_PACKED_RESIZE,
    );
    sn_destroy(&mut size_sn as *mut _ as *mut c_void);
    sn_destroy(&mut resize_sn as *mut _ as *mut c_void);

    let api = GdApi {
        library: library as usize,
        sn_new,
        str_new,
        sn_destroy,
        str_destroy,
        pba_destroy: get_dtor(VARIANT_TYPE_PACKED_BYTE_ARRAY),
        pi32_ctor: get_ctor(VARIANT_TYPE_PACKED_INT32_ARRAY, 0),
        pi32_destroy: get_dtor(VARIANT_TYPE_PACKED_INT32_ARRAY),
        pi64_ctor: get_ctor(VARIANT_TYPE_PACKED_INT64_ARRAY, 0),
        pi64_destroy: get_dtor(VARIANT_TYPE_PACKED_INT64_ARRAY),
        pf32_destroy: get_dtor(VARIANT_TYPE_PACKED_FLOAT32_ARRAY),
        pv2_ctor: get_ctor(VARIANT_TYPE_PACKED_VECTOR2_ARRAY, 0),
        pv2_destroy: get_dtor(VARIANT_TYPE_PACKED_VECTOR2_ARRAY),
        pba_size,
        pi32_size,
        pf32_size,
        pi32_resize,
        pi64_resize,
        pv2_resize,
        pba_idx_const,
        pi32_idx,
        pi32_idx_const,
        pi64_idx,
        pf32_idx_const,
        pv2_idx,
        var_from_bool: get_var_from(VARIANT_TYPE_BOOL),
        var_to_bool: get_var_to(VARIANT_TYPE_BOOL),
        var_from_int: get_var_from(VARIANT_TYPE_INT),
        var_to_int: get_var_to(VARIANT_TYPE_INT),
        var_to_vec2: get_var_to(VARIANT_TYPE_VECTOR2),
        var_to_vec2i: get_var_to(VARIANT_TYPE_VECTOR2I),
        var_to_pba: get_var_to(VARIANT_TYPE_PACKED_BYTE_ARRAY),
        var_from_pi32: get_var_from(VARIANT_TYPE_PACKED_INT32_ARRAY),
        var_to_pi32: get_var_to(VARIANT_TYPE_PACKED_INT32_ARRAY),
        var_from_pi64: get_var_from(VARIANT_TYPE_PACKED_INT64_ARRAY),
        var_to_pf32: get_var_to(VARIANT_TYPE_PACKED_FLOAT32_ARRAY),
        var_from_pv2: get_var_from(VARIANT_TYPE_PACKED_VECTOR2_ARRAY),
        construct_object,
        object_set_instance,
        register_class,
        register_method,
        unregister_class,
        class_sn: make_sn(sn_new, c"TacPlanNativeSim"),
        parent_sn: make_sn(sn_new, c"RefCounted"),
    };
    let _ = API.set(api);

    (*r_initialization).minimum_initialization_level = INIT_LEVEL_SCENE;
    (*r_initialization).userdata = ptr::null_mut();
    (*r_initialization).initialize = Some(initialize_level);
    (*r_initialization).deinitialize = Some(deinitialize_level);
    1
}
