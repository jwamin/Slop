//! The game's pictures, upscaled, and which of them show where.
use crate::text;
use pid_data::{shapes::Sprite, Game};

/// Doubles a picture `passes` times with xBR, which follows edges in the art
/// instead of turning each pixel into a block.
pub(crate) fn upscale(width: usize, height: usize, rgba: Vec<u8>, passes: u32) -> Sprite {
    let mut block = xbr::Block::new(rgba, width as u32, height as u32);
    for _ in 0..passes {
        block = xbr::x2(block);
    }
    Sprite {
        width: block.width as usize,
        height: block.height as usize,
        rgba: block.bytes,
    }
}

/// Names one picture, so that each need only be made once.
#[derive(Clone, Copy, PartialEq, Eq, Hash, Debug)]
pub enum Art {
    Item(u16),
    /// A monster type in a pose.
    Monster {
        kind: u16,
        descriptor: u16,
    },
    /// Any plain picture, in its set's first colours.
    Shape {
        set: u8,
        shape: usize,
    },
}

/// The picture at its original size.
pub(crate) fn original(game: &Game, art: Art) -> Option<Sprite> {
    match art {
        Art::Item(kind) => game.item_sprite(kind),
        Art::Monster { kind, descriptor } => {
            let posed = game
                .start
                .levels
                .iter()
                .flat_map(|l| &l.monsters)
                .find(|m| (m.kind, m.descriptor) == (kind, descriptor))?;
            game.monster_sprite(posed)
        }
        Art::Shape { set, shape } => game.shapes.sprite(set, shape, 0),
    }
}

/// The picture as it is shown: at twice its original size, or as it is if
/// already wide.
pub fn sprite(game: &Game, art: Art) -> Option<Sprite> {
    let s = original(game, art)?;
    let passes = u32::from(s.width <= 256);
    Some(upscale(s.width, s.height, s.rgba, passes))
}

pub struct Captioned {
    pub art: Art,
    pub caption: String,
}

/// What is pictured on a square's page: the monsters, then the items.
pub fn square(game: &Game, level: usize, x: usize, y: usize) -> Vec<Captioned> {
    let start = &game.start.levels[level];
    let monsters = start
        .monsters
        .iter()
        .filter(|m| (m.x, m.y) == (x, y))
        .map(|m| Captioned {
            art: Art::Monster {
                kind: m.kind,
                descriptor: m.descriptor,
            },
            caption: text::name(&game.monster_names, m.kind),
        });
    let items = start
        .piles
        .iter()
        .filter(|p| (p.x, p.y) == (x, y))
        .flat_map(|p| &p.items)
        .map(|i| Captioned {
            art: Art::Item(i.kind),
            caption: text::name(&game.item_names, i.kind),
        });
    monsters.chain(items).collect()
}

pub struct PictureSet {
    pub label: String,
    set: u8,
    shapes: usize,
}

impl PictureSet {
    /// Every picture in the set. Some have no plain bitmap to show.
    pub fn pictures(&self) -> impl Iterator<Item = Captioned> + '_ {
        (0..self.shapes).map(|shape| Captioned {
            art: Art::Shape {
                set: self.set,
                shape,
            },
            caption: shape.to_string(),
        })
    }
}

pub fn sets(game: &Game) -> Vec<PictureSet> {
    game.shapes
        .sets()
        .map(|set| PictureSet {
            label: format!("Picture set {set}"),
            set,
            shapes: game.shapes.len(set),
        })
        .collect()
}
