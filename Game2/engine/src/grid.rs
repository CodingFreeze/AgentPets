//! Tile-grid helpers and A* pathfinding over a passability closure.

use std::collections::BinaryHeap;

/// A* on a bounded grid. `passable(x, y)` decides walkability; the goal tile
/// itself must be passable. Returns the path including start and goal, or
/// None. `max_cost` bounds the search so villagers never stall the frame.
pub fn astar(
    w: i32,
    h: i32,
    start: (i32, i32),
    goal: (i32, i32),
    max_cost: i32,
    passable: impl Fn(i32, i32) -> bool,
) -> Option<Vec<(i32, i32)>> {
    if start == goal {
        return Some(vec![start]);
    }
    if !in_bounds(w, h, goal.0, goal.1) || !passable(goal.0, goal.1) {
        return None;
    }
    let idx = |x: i32, y: i32| (y * w + x) as usize;
    let size = (w * h) as usize;
    let mut g_cost: Vec<i32> = vec![i32::MAX; size];
    let mut came: Vec<i32> = vec![-1; size];
    let mut open: BinaryHeap<Node> = BinaryHeap::new();

    g_cost[idx(start.0, start.1)] = 0;
    open.push(Node {
        f: manhattan(start, goal),
        g: 0,
        x: start.0,
        y: start.1,
    });

    while let Some(node) = open.pop() {
        if (node.x, node.y) == goal {
            let mut path = vec![goal];
            let mut cur = idx(goal.0, goal.1);
            while came[cur] >= 0 {
                cur = came[cur] as usize;
                path.push((cur as i32 % w, cur as i32 / w));
            }
            path.reverse();
            return Some(path);
        }
        if node.g > g_cost[idx(node.x, node.y)] || node.g >= max_cost {
            continue;
        }
        for (dx, dy) in [(0, -1), (0, 1), (-1, 0), (1, 0)] {
            let (nx, ny) = (node.x + dx, node.y + dy);
            if !in_bounds(w, h, nx, ny) || !passable(nx, ny) {
                continue;
            }
            let ng = node.g + 1;
            if ng < g_cost[idx(nx, ny)] {
                g_cost[idx(nx, ny)] = ng;
                came[idx(nx, ny)] = idx(node.x, node.y) as i32;
                open.push(Node {
                    f: ng + manhattan((nx, ny), goal),
                    g: ng,
                    x: nx,
                    y: ny,
                });
            }
        }
    }
    None
}

pub fn in_bounds(w: i32, h: i32, x: i32, y: i32) -> bool {
    x >= 0 && y >= 0 && x < w && y < h
}

fn manhattan(a: (i32, i32), b: (i32, i32)) -> i32 {
    (a.0 - b.0).abs() + (a.1 - b.1).abs()
}

#[derive(PartialEq, Eq)]
struct Node {
    f: i32,
    g: i32,
    x: i32,
    y: i32,
}

impl Ord for Node {
    fn cmp(&self, other: &Self) -> std::cmp::Ordering {
        other.f.cmp(&self.f) // min-heap by f
    }
}

impl PartialOrd for Node {
    fn partial_cmp(&self, other: &Self) -> Option<std::cmp::Ordering> {
        Some(self.cmp(other))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn finds_straight_path() {
        let path = astar(10, 10, (0, 0), (3, 0), 100, |_, _| true).unwrap();
        assert_eq!(path.first(), Some(&(0, 0)));
        assert_eq!(path.last(), Some(&(3, 0)));
        assert_eq!(path.len(), 4);
    }

    #[test]
    fn routes_around_walls() {
        // wall at x == 2 except y == 5
        let passable = |x: i32, y: i32| x != 2 || y == 5;
        let path = astar(10, 10, (0, 0), (4, 0), 1000, passable).unwrap();
        assert!(path.contains(&(2, 5)));
        for window in path.windows(2) {
            let d = (window[0].0 - window[1].0).abs() + (window[0].1 - window[1].1).abs();
            assert_eq!(d, 1, "path steps are adjacent");
        }
    }

    #[test]
    fn unreachable_returns_none() {
        let passable = |x: i32, _: i32| x != 2;
        assert!(astar(10, 10, (0, 0), (4, 0), 1000, passable).is_none());
    }

    #[test]
    fn respects_max_cost() {
        assert!(astar(100, 100, (0, 0), (99, 99), 20, |_, _| true).is_none());
    }
}
