//! Pictures from the `.256` resources of the `Shapes` file.
use crate::{bad, be16, be32, rsrc, take, Result};
use std::{collections::BTreeMap, path::Path};

const ENTRY: &str = "__MACOSX/._Shapes";
const MAX_UNPACKED: usize = 16 << 20;
/// Pixel values below this are not in the colour table; they are transparent.
const FIRST_COLOUR: u8 = 3;
const MIRRORED: u16 = 0x4000;
/// Shape types that are plain bitmaps. Types 2 to 5 are angled wall textures,
/// which this reader does not reconstruct.
const PLAIN: [u16; 2] = [1, 6];

#[derive(Clone)]
pub struct Sprite {
    pub width: usize,
    pub height: usize,
    /// Straight (not premultiplied) RGBA, row by row.
    pub rgba: Vec<u8>,
}

struct Shape {
    kind: u16,
    flags: u16,
    width: usize,
    height: usize,
    pixels: Vec<u8>,
}

struct Set {
    colours_per_table: usize,
    colours: Vec<[u8; 3]>,
    shapes: Vec<Shape>,
}

pub struct Shapes(BTreeMap<u8, Set>);

impl Shapes {
    /// Numbers of the sets present.
    pub fn sets(&self) -> impl Iterator<Item = u8> + '_ {
        self.0.keys().copied()
    }

    pub fn len(&self, set: u8) -> usize {
        self.0.get(&set).map_or(0, |s| s.shapes.len())
    }

    /// `None` if there is no such picture or it is not a plain bitmap.
    pub fn sprite(&self, set: u8, shape: usize, table: usize) -> Option<Sprite> {
        let set = self.0.get(&set)?;
        let shape = set.shapes.get(shape)?;
        if !PLAIN.contains(&shape.kind) || shape.pixels.is_empty() {
            return None;
        }
        let n = set.colours_per_table;
        let start = n * table;
        let colours = set
            .colours
            .get(start..start + n)
            .or_else(|| set.colours.get(..n))?;
        let mut rgba = Vec::with_capacity(shape.pixels.len() * 4);
        for row in shape.pixels.chunks_exact(shape.width) {
            for x in 0..shape.width {
                let x = if shape.flags & MIRRORED != 0 {
                    shape.width - 1 - x
                } else {
                    x
                };
                match row[x]
                    .checked_sub(FIRST_COLOUR)
                    .and_then(|i| colours.get(i as usize))
                {
                    Some(&[r, g, b]) => rgba.extend([r, g, b, 255]),
                    None => rgba.extend([0; 4]),
                }
            }
        }
        Some(Sprite {
            width: shape.width,
            height: shape.height,
            rgba,
        })
    }
}

pub fn from_zip(path: &Path) -> Result<Shapes> {
    let fork = rsrc::from_zip(path, ENTRY)?;
    let mut sets = BTreeMap::new();
    for id in fork.ids(*b".256") {
        let number = u8::try_from(id - 128).map_err(|_| bad(format!("picture set {id}")))?;
        sets.insert(number, set(&unpack(fork.get(*b".256", id)?)?)?);
    }
    Ok(Shapes(sets))
}

/// Run-length coding: a length, then runs of `n + 3` copies (`n < 128`) or
/// `n - 127` literal bytes.
fn unpack(d: &[u8]) -> Result<Vec<u8>> {
    let size = be32(d, 0)? as usize;
    if size > MAX_UNPACKED {
        return Err(bad("picture set is implausibly large"));
    }
    let mut out = Vec::with_capacity(size);
    let mut at = 4;
    while out.len() < size {
        let n = take(d, at, 1)?[0] as usize;
        if n < 128 {
            let value = take(d, at + 1, 1)?[0];
            out.resize(out.len() + n + 3, value);
            at += 2;
        } else {
            out.extend_from_slice(take(d, at + 1, n - 127)?);
            at += 1 + n - 127;
        }
    }
    if out.len() != size {
        return Err(bad("picture set does not unpack to its stated size"));
    }
    Ok(out)
}

fn set(d: &[u8]) -> Result<Set> {
    let count = be16(d, 0)? as usize;
    let (shapes, bitmaps, pixels) = (
        be32(d, 2)? as usize,
        be32(d, 6)? as usize,
        be32(d, 10)? as usize,
    );
    let (tables, colours_per_table) = (be16(d, 0x14)? as usize, be16(d, 0x16)? as usize);
    let colours = (0..tables * colours_per_table)
        .map(|i| {
            let c = take(d, 0x18 + 8 * i, 8)?;
            Ok([c[2], c[4], c[6]])
        })
        .collect::<Result<_>>()?;
    let shapes = (0..count)
        .map(|i| {
            let at = shapes + 32 * i;
            let bitmap = bitmaps + 16 * be16(d, at + 4)? as usize;
            let (width, height) = (be16(d, bitmap + 4)? as usize, be16(d, bitmap + 6)? as usize);
            let start = pixels + be32(d, bitmap)? as usize;
            Ok(Shape {
                kind: be16(d, at)?,
                flags: be16(d, at + 2)?,
                width,
                height,
                pixels: take(d, start, width * height)?.to_vec(),
            })
        })
        .collect::<Result<_>>()?;
    Ok(Set {
        colours_per_table,
        colours,
        shapes,
    })
}
