//! Readers for the data files of Pathways Into Darkness (Mac port v2.2).
pub mod exe;
pub mod maps;
pub mod rsrc;
pub mod shapes;
pub mod start;
pub mod talk;

use std::{collections::BTreeMap, fmt, fs, path::Path};

#[derive(Debug)]
pub enum Error {
    Io(std::io::Error),
    Format(String),
}

impl fmt::Display for Error {
    fn fmt(&self, f: &mut fmt::Formatter) -> fmt::Result {
        match self {
            Error::Io(e) => write!(f, "{e}"),
            Error::Format(m) => f.write_str(m),
        }
    }
}
impl std::error::Error for Error {}
impl From<std::io::Error> for Error {
    fn from(e: std::io::Error) -> Self {
        Error::Io(e)
    }
}
pub type Result<T> = std::result::Result<T, Error>;

pub(crate) fn bad(m: impl Into<String>) -> Error {
    Error::Format(m.into())
}
pub(crate) fn take(d: &[u8], at: usize, len: usize) -> Result<&[u8]> {
    at.checked_add(len)
        .and_then(|end| d.get(at..end))
        .ok_or_else(|| bad(format!("truncated data at offset {at:#x}")))
}
pub(crate) fn be16(d: &[u8], at: usize) -> Result<u16> {
    Ok(u16::from_be_bytes(take(d, at, 2)?.try_into().unwrap()))
}
pub(crate) fn be32(d: &[u8], at: usize) -> Result<u32> {
    Ok(u32::from_be_bytes(take(d, at, 4)?.try_into().unwrap()))
}

/// Mac OS Roman, limited to the characters the game's names can contain.
pub(crate) fn mac_roman(bytes: &[u8]) -> String {
    bytes
        .iter()
        .map(|&b| match b {
            0..=0x7f => b as char,
            0xc9 => '…',
            0xd0 => '–',
            0xd1 => '—',
            0xd2 => '“',
            0xd3 => '”',
            0xd4 => '‘',
            0xd5 => '’',
            _ => '\u{fffd}',
        })
        .collect()
}

pub struct Game {
    pub maps: Vec<maps::Level>,
    pub start: start::Start,
    pub item_names: Vec<String>,
    pub monster_names: Vec<String>,
    pub tables: exe::Tables,
    /// Keyed by a body's conversation code.
    pub talk: BTreeMap<u8, talk::Conversation>,
    pub shapes: shapes::Shapes,
}

impl Game {
    /// Damage available from ammunition in floor piles if every round hits,
    /// before the skill adjustment. Excludes crystals, which recharge.
    pub fn ammo_damage(&self) -> u32 {
        self.start
            .levels
            .iter()
            .flat_map(|l| &l.piles)
            .flat_map(|p| &p.items)
            .filter_map(|i| {
                let weapon = match i.kind {
                    51 => 46,
                    52 => 48,
                    53..=55 => 49,
                    58..=60 => 50,
                    _ => return None,
                };
                Some(i.value as u32 * exe::weapon_damage(weapon, Some(i.kind))? as u32)
            })
            .sum()
    }
}

impl Game {
    /// The picture of a monster as it is posed when a new game starts.
    pub fn monster_sprite(&self, monster: &start::Placed) -> Option<shapes::Sprite> {
        let kind = self.tables.monsters.get(monster.kind as usize)?;
        let (set, shape) = start::descriptor(monster.descriptor)?;
        self.shapes.sprite(set, shape, kind.colour_table)
    }

    /// The inventory picture of an item type. These are in set 0.
    pub fn item_sprite(&self, kind: u16) -> Option<shapes::Sprite> {
        let item = self.tables.items.get(kind as usize)?;
        self.shapes.sprite(0, item.picture, 0)
    }
}

/// Loads everything from a `Pathways Into Darkness.app` directory. Read-only.
pub fn load(app: &Path) -> Result<Game> {
    let contents = app.join("Contents");
    let read = |file: &str| {
        let path = contents.join(file);
        fs::read(&path).map_err(|e| bad(format!("{}: {e}", path.display())))
    };
    let exe = read("MacOS/Pathways Into Darkness")?;
    let tables = exe::parse(&exe)?;
    let maps = maps::parse(&read("Resources/Maps")?)?;
    let zip = contents.join("Resources/PathwaysResources.zip");
    let fork = rsrc::from_zip(&zip, "__MACOSX/._Pathways Into Darkness")?;
    let start = start::parse(fork.get(*b"dpin", 128)?, &tables.items)?;
    let mut talk = BTreeMap::new();
    for body in maps.iter().flat_map(|l| &l.bodies) {
        let script = fork.get(*b"scri", 128 + body.code as i16)?;
        let memory = start.flags.get(body.code as usize).copied().unwrap_or(0);
        let mut conversation = talk::parse(script, memory)?;
        conversation.name = talk::name(body.code);
        talk.insert(body.code, conversation);
    }
    Ok(Game {
        talk,
        shapes: shapes::from_zip(&zip)?,
        maps,
        start,
        item_names: rsrc::string_list(fork.get(*b"STR#", 2000)?)?,
        monster_names: rsrc::string_list(fork.get(*b"STR#", 2001)?)?,
        tables,
    })
}
