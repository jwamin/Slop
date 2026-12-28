use crate::{bad, be16, mac_roman, take, Result};

pub const SIZE: usize = 32;
pub const LEVELS: usize = 25;
const RECORD: usize = 16834;
const GRID: usize = 0x1c2;

pub struct Spawn {
    pub monster: u16,
    /// Chance out of 256, rolled on each step.
    pub weight: u16,
}

pub struct Level {
    pub name: String,
    pub spawns: Vec<Spawn>,
    squares: Vec<Square>,
    pub bodies: Vec<Body>,
}

#[derive(Clone, Copy, Default)]
struct Square {
    kind: u8,
    code: u8,
    /// Door direction or marker sub-kind, looked up in the level header.
    detail: u16,
}

/// What a square is, as far as the game's own map shows it.
#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Feature {
    Wall,
    Floor,
    Door,
    Ladder,
    /// Drawn with a symbol whose meaning has not been identified.
    Mark,
    Pillar,
    Body,
    SaveRune,
    /// Drawn as plain floor; its purpose has not been identified.
    Hidden(u8),
}

/// A dead person the player can question.
pub struct Body {
    pub x: usize,
    pub y: usize,
    /// The game loads `scri` resource 128 plus this.
    pub code: u8,
}

impl Level {
    fn at(&self, x: usize, y: usize) -> Square {
        self.squares[y * SIZE + x]
    }

    pub fn feature(&self, x: usize, y: usize) -> Feature {
        let s = self.at(x, y);
        match (s.kind, s.detail) {
            (0, _) => Feature::Wall,
            (5, _) if s.code <= 3 => Feature::Wall,
            (1, _) => Feature::Floor,
            (2, _) => Feature::Door,
            (3, 0 | 1) => Feature::Ladder,
            (3, 2 | 3) => Feature::Mark,
            (6, _) => Feature::Body,
            (7, _) => Feature::Pillar,
            (9, _) => Feature::SaveRune,
            (kind, _) => Feature::Hidden(kind),
        }
    }

    /// Whether the square is solid rock: type 0 itself.
    pub fn is_rock(&self, x: usize, y: usize) -> bool {
        self.at(x, y).kind == 0
    }

    /// The picture number in set [`TILE_SET`] that the game's map draws here,
    /// following the routine at 0x1000260f6. Two differences: every square
    /// counts as explored, and doors show even while closed.
    pub fn tile(&self, x: usize, y: usize) -> usize {
        let s = self.at(x, y);
        match self.feature(x, y) {
            Feature::Wall => {
                let wall = |x: Option<usize>, y: Option<usize>| match (x, y) {
                    (Some(x), Some(y)) if x < SIZE && y < SIZE => {
                        self.feature(x, y) == Feature::Wall
                    }
                    _ => false,
                };
                // Neighbours north, west, south and east are bits 0 to 3.
                usize::from(wall(Some(x), y.checked_sub(1)))
                    + 2 * usize::from(wall(x.checked_sub(1), Some(y)))
                    + 4 * usize::from(wall(Some(x), Some(y + 1)))
                    + 8 * usize::from(wall(Some(x + 1), Some(y)))
            }
            Feature::Door => 22 - usize::from(s.detail & 1),
            Feature::Ladder => 17 - usize::from(s.detail),
            Feature::Mark => 20,
            Feature::Pillar => 18,
            Feature::Body if s.code < 0x80 => 23,
            Feature::Body => 25,
            Feature::SaveRune => 24,
            Feature::Floor | Feature::Hidden(_) => 19,
        }
    }
}

/// The picture set holding the map tiles.
pub const TILE_SET: u8 = 62;

pub fn parse(d: &[u8]) -> Result<Vec<Level>> {
    if d.len() != LEVELS * RECORD {
        return Err(bad(format!(
            "Maps is {} bytes, expected {}",
            d.len(),
            LEVELS * RECORD
        )));
    }
    d.chunks_exact(RECORD)
        .map(|r| {
            let name = mac_roman(take(r, 1, r[0] as usize)?);
            let mut spawns = Vec::new();
            for i in 0..3 {
                let (monster, weight) = (be16(r, 0x1b6 + 4 * i)?, be16(r, 0x1b8 + 4 * i)?);
                if weight > 0 {
                    spawns.push(Spawn { monster, weight });
                }
            }
            let mut squares = vec![Square::default(); SIZE * SIZE];
            let mut bodies = Vec::new();
            for y in 0..SIZE {
                for x in 0..SIZE {
                    let at = GRID + x * 16 + y * 512;
                    let (kind, code) = (r[at + 0xe] & 0x0f, r[at + 0xf]);
                    let detail = match kind {
                        2 => be16(r, 0xa2 + 8 * code as usize)?,
                        3 => be16(r, 0x116 + 8 * code as usize)?,
                        _ => 0,
                    };
                    squares[y * SIZE + x] = Square { kind, code, detail };
                    // The game reads the code as signed and ignores negative ones.
                    if kind == 6 && code < 0x80 {
                        bodies.push(Body { x, y, code });
                    }
                }
            }
            Ok(Level {
                name,
                spawns,
                squares,
                bodies,
            })
        })
        .collect()
}
