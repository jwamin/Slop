//! Classic Mac resource fork, stored as AppleDouble inside the app's zip.
use crate::{bad, be16, be32, mac_roman, take, Result};
use std::{collections::HashMap, fs::File, io::Read, path::Path};

const MAX_FORK: u64 = 64 << 20;

pub struct Fork(HashMap<([u8; 4], i16), Vec<u8>>);

impl Fork {
    pub fn ids(&self, kind: [u8; 4]) -> impl Iterator<Item = i16> + '_ {
        self.0.keys().filter(move |k| k.0 == kind).map(|k| k.1)
    }

    pub fn get(&self, kind: [u8; 4], id: i16) -> Result<&[u8]> {
        self.0.get(&(kind, id)).map(Vec::as_slice).ok_or_else(|| {
            bad(format!(
                "resource {} {id} is missing",
                String::from_utf8_lossy(&kind)
            ))
        })
    }
}

/// Reads the resource fork of one `__MACOSX/._*` entry.
pub fn from_zip(path: &Path, entry_name: &str) -> Result<Fork> {
    let mut zip = zip::ZipArchive::new(File::open(path)?).map_err(|e| bad(e.to_string()))?;
    let entry = zip
        .by_name(entry_name)
        .map_err(|e| bad(format!("{entry_name}: {e}")))?;
    let mut data = Vec::new();
    entry.take(MAX_FORK).read_to_end(&mut data)?;
    parse(apple_double(&data)?)
}

fn apple_double(d: &[u8]) -> Result<&[u8]> {
    if be32(d, 0)? != 0x0005_1607 {
        return Err(bad("not an AppleDouble file"));
    }
    for i in 0..be16(d, 24)? as usize {
        let at = 26 + 12 * i;
        if be32(d, at)? == 2 {
            return take(d, be32(d, at + 4)? as usize, be32(d, at + 8)? as usize);
        }
    }
    Err(bad("AppleDouble file has no resource fork"))
}

fn parse(d: &[u8]) -> Result<Fork> {
    let (data, map) = (be32(d, 0)? as usize, be32(d, 4)? as usize);
    let types = map + be16(d, map + 24)? as usize;
    let mut out = HashMap::new();
    // Counts are stored minus one; 0xFFFF therefore means none.
    for t in 0..be16(d, types)?.wrapping_add(1) as usize {
        let at = types + 2 + 8 * t;
        let kind: [u8; 4] = take(d, at, 4)?.try_into().unwrap();
        let refs = types + be16(d, at + 6)? as usize;
        for i in 0..be16(d, at + 4)? as usize + 1 {
            let r = refs + 12 * i;
            let id = be16(d, r)? as i16;
            let start = data + (be32(d, r + 4)? & 0x00ff_ffff) as usize;
            let len = be32(d, start)? as usize;
            out.insert((kind, id), take(d, start + 4, len)?.to_vec());
        }
    }
    Ok(Fork(out))
}

pub fn string_list(d: &[u8]) -> Result<Vec<String>> {
    let mut at = 2;
    (0..be16(d, 0)?)
        .map(|_| {
            let len = take(d, at, 1)?[0] as usize;
            let s = mac_roman(take(d, at + 1, len)?);
            at += 1 + len;
            Ok(s)
        })
        .collect()
}
