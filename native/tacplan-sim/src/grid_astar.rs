use std::cmp::Ordering;
use std::collections::BinaryHeap;

pub const FLAG_SOLID: u8 = 1 << 0;
pub const FLAG_DOOR: u8 = 1 << 1;
pub const FLAG_DOOR_OPEN: u8 = 1 << 2;

const ORTHO: [(i32, i32); 4] = [(1, 0), (-1, 0), (0, 1), (0, -1)];

#[derive(Copy, Clone, Debug, Default, Eq, PartialEq, Hash)]
#[repr(C)]
pub struct Cell {
    pub x: i32,
    pub y: i32,
}

impl Cell {
    #[inline]
    pub const fn new(x: i32, y: i32) -> Self {
        Self { x, y }
    }
}

#[derive(Clone, Debug)]
pub struct GridMap {
    pub width: i32,
    pub height: i32,
    pub cells: Vec<u8>,
}

impl GridMap {
    pub fn new(width: i32, height: i32) -> Self {
        let w = width.max(1);
        let h = height.max(1);
        Self {
            width: w,
            height: h,
            cells: vec![0u8; (w * h) as usize],
        }
    }

    pub fn from_flags(width: i32, height: i32, flags: &[u8]) -> Option<Self> {
        if width <= 0 || height <= 0 {
            return None;
        }
        let needed = (width as usize).checked_mul(height as usize)?;
        if flags.len() < needed {
            return None;
        }
        Some(Self {
            width,
            height,
            cells: flags[..needed].to_vec(),
        })
    }

    #[inline]
    pub fn in_bounds(&self, c: Cell) -> bool {
        c.x >= 0 && c.y >= 0 && c.x < self.width && c.y < self.height
    }

    #[inline]
    pub fn idx(&self, c: Cell) -> usize {
        (c.y * self.width + c.x) as usize
    }

    #[inline]
    pub fn set_solid(&mut self, c: Cell, solid: bool) {
        if self.in_bounds(c) {
            let i = self.idx(c);
            if solid {
                self.cells[i] |= FLAG_SOLID;
            } else {
                self.cells[i] &= !FLAG_SOLID;
            }
        }
    }

    #[inline]
    pub fn set_door(&mut self, c: Cell, open: bool) {
        if self.in_bounds(c) {
            let i = self.idx(c);
            self.cells[i] |= FLAG_DOOR;
            if open {
                self.cells[i] |= FLAG_DOOR_OPEN;
            } else {
                self.cells[i] &= !FLAG_DOOR_OPEN;
            }
        }
    }

    #[inline]
    pub fn is_solid(&self, c: Cell) -> bool {
        if !self.in_bounds(c) {
            return true;
        }
        let f = self.cells[self.idx(c)];
        if (f & FLAG_DOOR) != 0 {
            return (f & FLAG_DOOR_OPEN) == 0;
        }
        (f & FLAG_SOLID) != 0
    }

    #[inline]
    pub fn is_wall(&self, c: Cell, through_doors: bool) -> bool {
        if !self.in_bounds(c) {
            return true;
        }
        let f = self.cells[self.idx(c)];
        let is_door = (f & FLAG_DOOR) != 0;
        self.is_solid(c) && !(through_doors && is_door)
    }
}

#[derive(Copy, Clone, Eq, PartialEq)]
struct OpenNode {
    f: i32,
    g: i32,
    cell: Cell,
}

impl Ord for OpenNode {
    fn cmp(&self, other: &Self) -> Ordering {
        other
            .f
            .cmp(&self.f)
            .then_with(|| other.cell.x.cmp(&self.cell.x))
            .then_with(|| other.cell.y.cmp(&self.cell.y))
    }
}

impl PartialOrd for OpenNode {
    fn partial_cmp(&self, other: &Self) -> Option<Ordering> {
        Some(self.cmp(other))
    }
}

#[inline]
fn heuristic(a: Cell, b: Cell) -> i32 {
    (a.x - b.x).abs() + (a.y - b.y).abs()
}

pub fn find_path(map: &GridMap, start: Cell, goal: Cell, through_doors: bool) -> Vec<Cell> {
    if !map.in_bounds(start)
        || !map.in_bounds(goal)
        || map.is_wall(start, through_doors)
        || map.is_wall(goal, through_doors)
    {
        return Vec::new();
    }
    let total = (map.width * map.height) as usize;
    let mut g_score = vec![i32::MAX; total];
    let mut closed = vec![false; total];
    let mut parent = vec![-1i32; total];
    let mut open = BinaryHeap::new();

    let s_idx = map.idx(start);
    g_score[s_idx] = 0;
    open.push(OpenNode {
        f: 0,
        g: 0,
        cell: start,
    });

    while let Some(cur) = open.pop() {
        let c_idx = map.idx(cur.cell);
        if cur.cell == goal {
            let mut path = Vec::new();
            let mut trace = c_idx as i32;
            while trace >= 0 {
                let x = trace % map.width;
                let y = trace / map.width;
                path.push(Cell::new(x, y));
                trace = parent[trace as usize];
            }
            path.reverse();
            return path;
        }
        if closed[c_idx] {
            continue;
        }
        closed[c_idx] = true;
        let cur_g = g_score[c_idx];

        for &(dx, dy) in &ORTHO {
            let nb = Cell::new(cur.cell.x + dx, cur.cell.y + dy);
            if !map.in_bounds(nb) || map.is_wall(nb, through_doors) {
                continue;
            }
            let n_idx = map.idx(nb);
            if closed[n_idx] {
                continue;
            }
            let ng = cur_g + 1;
            if ng < g_score[n_idx] {
                g_score[n_idx] = ng;
                parent[n_idx] = c_idx as i32;
                open.push(OpenNode {
                    f: ng + heuristic(nb, goal),
                    g: ng,
                    cell: nb,
                });
            }
        }
    }
    Vec::new()
}
