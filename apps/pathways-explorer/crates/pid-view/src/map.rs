//! The level map: its picture, what is marked on it and how far it zooms.
use crate::pictures::{upscale, Art};
use pid_data::{
    maps::{SIZE, TILE_SET},
    shapes::Sprite,
    Game,
};

/// Width of a square on screen, in pixels.
pub const ZOOM_MIN: i32 = 8;
pub const ZOOM_MAX: i32 = 56;
pub const ZOOM_STEP: i32 = 8;
pub const ZOOM_START: i32 = 24;
/// Small squares show dots; from this size up there is room for pictures.
pub const PICTURES_FROM: i32 = 40;

/// The space left around a picture, in squares.
const MARGIN: f64 = 0.05;

/// A level's tiles joined into one picture and then upscaled, so that walls
/// are smoothed across square boundaries.
pub fn level_picture(game: &Game, level: usize) -> Option<Sprite> {
    const TILE: usize = 8;
    let side = SIZE * TILE;
    let mut rgba = vec![0; side * side * 4];
    for y in 0..SIZE {
        for x in 0..SIZE {
            let tile = game
                .shapes
                .sprite(TILE_SET, game.maps[level].tile(x, y), 0)?;
            if (tile.width, tile.height) != (TILE, TILE) {
                return None;
            }
            for (row, pixels) in tile.rgba.chunks_exact(TILE * 4).enumerate() {
                let at = ((y * TILE + row) * side + x * TILE) * 4;
                rgba[at..at + TILE * 4].copy_from_slice(pixels);
            }
        }
    }
    Some(upscale(side, side, rgba, 2))
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Layer {
    Items,
    Monsters,
}

/// Lengths are in squares from the map's top left.
pub struct Dot {
    pub x: f64,
    pub y: f64,
    pub r: f64,
    /// Red, green and blue, from 0 to 1.
    pub colour: (f64, f64, f64),
}

/// One thing on the map: a dot, or its picture once squares are large enough.
pub struct Mark {
    pub layer: Layer,
    pub square: (usize, usize),
    pub dot: Dot,
    /// `None` for a pile with nothing in it.
    pub art: Option<Art>,
}

/// Every mark on a level, in paint order.
pub fn marks(game: &Game, level: usize) -> Vec<Mark> {
    let start = &game.start.levels[level];
    let mark = |layer, (x, y): (usize, usize), art| {
        let (dx, colour) = match layer {
            Layer::Items => (0.72, (0.95, 0.75, 0.1)),
            Layer::Monsters => (0.3, (0.8, 0.1, 0.1)),
        };
        Mark {
            layer,
            square: (x, y),
            dot: Dot {
                x: x as f64 + dx,
                y: y as f64 + 0.65,
                r: 0.22,
                colour,
            },
            art,
        }
    };
    let items = start.piles.iter().map(|p| {
        let art = p.items.first().map(|i| Art::Item(i.kind));
        mark(Layer::Items, (p.x, p.y), art)
    });
    let monsters = start.monsters.iter().map(|m| {
        let art = Art::Monster {
            kind: m.kind,
            descriptor: m.descriptor,
        };
        mark(Layer::Monsters, (m.x, m.y), Some(art))
    });
    items.chain(monsters).collect()
}

/// Top left corner and size, in squares.
pub struct Rect {
    pub x: f64,
    pub y: f64,
    pub w: f64,
    pub h: f64,
}

/// Where a picture of the given size goes: centred in its square, as large as
/// its shape allows.
pub fn fit(square: (usize, usize), width: usize, height: usize) -> Rect {
    let scale = (1.0 - 2.0 * MARGIN) / width.max(height) as f64;
    let (w, h) = (width as f64 * scale, height as f64 * scale);
    Rect {
        x: square.0 as f64 + (1.0 - w) / 2.0,
        y: square.1 as f64 + (1.0 - h) / 2.0,
        w,
        h,
    }
}
