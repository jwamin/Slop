//! Who can be talked to, in the order they are listed.
use crate::text;
use pid_data::Game;

#[derive(Clone, Copy)]
pub struct Place {
    pub level: usize,
    pub x: usize,
    pub y: usize,
    pub code: u8,
}

/// The speakers by faction, then level.
pub fn places(game: &Game) -> Vec<Place> {
    let mut places: Vec<Place> = game
        .maps
        .iter()
        .enumerate()
        .flat_map(|(level, map)| {
            map.bodies.iter().map(move |b| Place {
                level,
                x: b.x,
                y: b.y,
                code: b.code,
            })
        })
        .filter(|p| game.talk.contains_key(&p.code))
        .collect();
    places.sort_by_key(|p| (game.talk[&p.code].faction, p.level, p.code));
    places
}

pub fn faction(game: &Game, place: Place) -> &'static str {
    game.talk[&place.code].faction
}

/// The heading over a faction's speakers.
pub fn heading(game: &Game, places: &[Place], of: &str) -> String {
    let count = places.iter().filter(|p| faction(game, **p) == of).count();
    format!("{of} ({count})")
}

/// A speaker's line in the list.
pub fn label(game: &Game, place: Place) -> String {
    format!(
        "{}  ·  {}",
        text::speaker_name(&game.talk[&place.code]),
        game.maps[place.level].name
    )
}
