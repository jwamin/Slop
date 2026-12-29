//! The `dpin` resource: the state a new game starts from.
use crate::{bad, be16, be32, exe::ItemType, maps::LEVELS, take, Result};

const PLAYER: usize = 0xb3c;
const BLOCK: usize = 0x2398;
/// Door states follow the last item, at 0x39C.
const ITEMS: usize = 40;
const MONSTERS: usize = 60;
const OBJECTS: usize = 500;
const NONE: u16 = 0xffff;

#[derive(Clone, Copy)]
pub struct Item {
    pub kind: u16,
    /// Rounds or charge; for a bag or box, the index of its first item.
    pub value: u16,
    /// How many containers (bags, boxes, guns) this item sits inside.
    pub depth: u8,
    next: u16,
}

pub struct Placed {
    pub kind: u16,
    pub hp: u16,
    pub x: usize,
    pub y: usize,
    /// The picture it starts with; see [`descriptor`].
    pub descriptor: u16,
}

/// Splits a picture number into its set and shape.
pub fn descriptor(d: u16) -> Option<(u8, usize)> {
    // The game maps other top bits to a second bank that start data never uses.
    (d & 0xe000 == 0xc000).then_some((((d >> 7) & 0x3f) as u8, (d & 0x7f) as usize))
}

pub struct Pile {
    pub x: usize,
    pub y: usize,
    /// Includes the contents of containers, each after its container.
    pub items: Vec<Item>,
}

pub struct LevelStart {
    pub monsters: Vec<Placed>,
    pub piles: Vec<Pile>,
    /// Allocated item records that no floor pile leads to. Purpose unknown.
    pub unlinked: Vec<Item>,
}

pub struct Start {
    pub health: u16,
    pub max_health: u16,
    /// What each speaker remembers, by conversation code.
    pub flags: Vec<u16>,
    pub levels: Vec<LevelStart>,
}

pub fn parse(d: &[u8], types: &[ItemType]) -> Result<Start> {
    if d.len() != PLAYER + LEVELS * BLOCK {
        return Err(bad(format!("dpin is {} bytes, unexpected size", d.len())));
    }
    Ok(Start {
        health: be16(d, 0x60)?,
        max_health: be16(d, 0x62)?,
        flags: (0..32)
            .map(|i| be16(d, 0x1b2 + 2 * i))
            .collect::<Result<_>>()?,
        levels: d[PLAYER..]
            .chunks_exact(BLOCK)
            .map(|b| level(b, types))
            .collect::<Result<_>>()?,
    })
}

fn square_of(b: &[u8], object: u16) -> Result<(usize, usize)> {
    if object as usize >= OBJECTS {
        return Err(bad(format!("object index {object} out of range")));
    }
    let at = 0x3d8 + 16 * object as usize;
    let (x, y) = (
        be32(b, at)? as usize / 1024,
        be32(b, at + 4)? as usize / 1024,
    );
    if x >= 32 || y >= 32 {
        return Err(bad(format!("object {object} lies outside the map")));
    }
    Ok((x, y))
}

fn level(b: &[u8], types: &[ItemType]) -> Result<LevelStart> {
    let count = be16(b, 0)? as usize;
    if count > MONSTERS {
        return Err(bad(format!("{count} monsters on one level")));
    }
    let monsters = (0..count)
        .map(|i| {
            let at = 2 + 8 * i;
            let (x, y) = square_of(b, be16(b, at + 6)?)?;
            let descriptor = be16(b, 0x3d8 + 16 * be16(b, at + 6)? as usize + 8)?;
            Ok(Placed {
                kind: be16(b, at)?,
                hp: be16(b, at + 2)?,
                x,
                y,
                descriptor,
            })
        })
        .collect::<Result<_>>()?;

    let records = (0..ITEMS)
        .map(|i| {
            let r = take(b, 0x25c + 8 * i, 8)?;
            Ok(Item {
                kind: be16(r, 0)?,
                value: be16(r, 4)?,
                depth: 0,
                next: be16(r, 6)?,
            })
        })
        .collect::<Result<Vec<_>>>()?;
    let mut seen = [false; ITEMS];
    let piles = (0..be16(b, 0x1e2)? as usize)
        .map(|i| {
            let (x, y) = square_of(b, be16(b, 0x1e4 + 4 * i)?)?;
            let mut items = Vec::new();
            follow(
                be16(b, 0x1e6 + 4 * i)?,
                &records,
                types,
                &mut seen,
                0,
                &mut items,
            )?;
            Ok(Pile { x, y, items })
        })
        .collect::<Result<_>>()?;
    let unlinked = records
        .iter()
        .zip(seen)
        .filter(|(r, linked)| !linked && r.kind != NONE)
        .map(|(r, _)| *r)
        .collect();
    Ok(LevelStart {
        monsters,
        piles,
        unlinked,
    })
}

/// Walks a sibling chain. `seen` rejects cycles, which bounds the recursion.
fn follow(
    mut index: u16,
    records: &[Item],
    types: &[ItemType],
    seen: &mut [bool; ITEMS],
    depth: u8,
    out: &mut Vec<Item>,
) -> Result<()> {
    while index != NONE {
        let i = index as usize;
        if i >= ITEMS || std::mem::replace(&mut seen[i], true) {
            return Err(bad(format!("broken item chain at record {i}")));
        }
        let item = records[i];
        out.push(Item { depth, ..item });
        let kind = types
            .get(item.kind as usize)
            .ok_or_else(|| bad(format!("unknown item type {}", item.kind)))?;
        if kind.capacity > 0 {
            follow(item.value, records, types, seen, depth + 1, out)?;
        }
        index = item.next;
    }
    Ok(())
}
