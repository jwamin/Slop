//! Tables compiled into the executable. Offsets are specific to one build.
use crate::{bad, be32, take, Result};
use sha2::{Digest, Sha256};

const SHA256: &str = "d479e89570a264ec6b470a1ecd87346f8f6a86c5663e5e4e66b74379cb1900be";
const X86_64: u32 = 0x0100_0007;
const MONSTERS: usize = 0x40300;
const ITEMS: usize = 0x40d70;
pub const MONSTER_TYPES: usize = 17;
pub const ITEM_TYPES: usize = 71;

#[derive(Clone, Copy)]
pub struct Monster {
    pub hp: i16,
    pub damage_min: i16,
    pub damage_max: i16,
    /// Which of its picture set's colour tables this monster uses.
    pub colour_table: usize,
}

#[derive(Clone, Copy)]
pub struct ItemType {
    /// Greater than zero for bags and boxes.
    pub capacity: i16,
    /// Shape number in picture set 0.
    pub picture: usize,
}

pub struct Tables {
    pub monsters: Vec<Monster>,
    pub items: Vec<ItemType>,
}

/// Base damage of one hit, before the player's skill adjustment.
/// From the routine at 0x100010d9f: `weapon` and `ammo` are item types.
pub fn weapon_damage(weapon: u16, ammo: Option<u16>) -> Option<u16> {
    match (weapon, ammo) {
        (45, _) => Some(20),        // Survival Knife
        (46, _) => Some(30),        // Walther P4
        (48, _) => Some(40),        // MP-41
        (49, Some(53)) => Some(65), // AK-47
        (49, Some(54)) => Some(80),
        (49, Some(55)) => Some(65),
        (50, Some(58)) => Some(600), // M-79
        (50, Some(59)) => Some(200),
        (50, Some(60)) => Some(400),
        _ => None,
    }
}

pub fn parse(file: &[u8]) -> Result<Tables> {
    let digest: String = Sha256::digest(file)
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect();
    if digest != SHA256 {
        return Err(bad(
            "unsupported executable: only the v2.2 build analysed is readable",
        ));
    }
    if be32(file, 0)? != 0xcafe_babe {
        return Err(bad("not a universal executable"));
    }
    let mut slice = None;
    for i in 0..be32(file, 4)? as usize {
        let at = 8 + 20 * i;
        if be32(file, at)? == X86_64 {
            slice = Some(take(
                file,
                be32(file, at + 8)? as usize,
                be32(file, at + 12)? as usize,
            )?);
        }
    }
    let slice = slice.ok_or_else(|| bad("no x86_64 slice"))?;
    let le = |at: usize| -> Result<i16> {
        Ok(i16::from_le_bytes(take(slice, at, 2)?.try_into().unwrap()))
    };
    let monsters = (0..MONSTER_TYPES)
        .map(|t| {
            let at = MONSTERS + 0x5c * t;
            let (base, range) = (le(at + 0x3c)?, le(at + 0x3e)?);
            Ok(Monster {
                hp: le(at + 6)?,
                damage_min: base,
                damage_max: base + (range - 1).max(0),
                // The high bits of the picture-set field.
                colour_table: (le(at + 4)? as u16 >> 12) as usize,
            })
        })
        .collect::<Result<_>>()?;
    let items = (0..ITEM_TYPES)
        .map(|t| {
            Ok(ItemType {
                capacity: le(ITEMS + 16 * t + 12)?,
                picture: le(ITEMS + 16 * t)?.max(0) as usize,
            })
        })
        .collect::<Result<_>>()?;
    Ok(Tables { monsters, items })
}
