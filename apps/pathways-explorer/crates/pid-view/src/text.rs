//! Wording of the inspector, speaker, level and game pages, and of the level list.
use crate::speakers::Place;
use pid_data::{
    maps::{Feature, SIZE},
    talk::Conversation,
    Game,
};
use std::{collections::BTreeMap, fmt::Write};

pub(crate) fn name(list: &[String], id: u16) -> String {
    match list.get(id as usize) {
        Some(n) if !n.is_empty() => n.clone(),
        _ => format!("unnamed type {id}"),
    }
}

pub fn square_name(feature: Feature) -> String {
    match feature {
        Feature::Wall => "wall".into(),
        Feature::Floor => "open floor".into(),
        Feature::Door => "door".into(),
        Feature::Ladder => "ladder".into(),
        Feature::Mark => "marked square, meaning not identified".into(),
        Feature::Pillar => "pillar".into(),
        Feature::Body => "where someone lies dead".into(),
        Feature::SaveRune => "save rune".into(),
        Feature::Hidden(n) => format!("square type {n}, not shown on the game's map"),
    }
}

pub fn square(g: &Game, level: usize, x: usize, y: usize) -> String {
    let start = &g.start.levels[level];
    let mut s = format!(
        "Square {x}, {y}\n{}\n",
        square_name(g.maps[level].feature(x, y))
    );
    for m in start.monsters.iter().filter(|m| (m.x, m.y) == (x, y)) {
        let _ = write!(s, "\n{}: {} hp", name(&g.monster_names, m.kind), m.hp);
        if let Some(t) = g.tables.monsters.get(m.kind as usize) {
            let _ = write!(s, ", hits for {}–{}", t.damage_min, t.damage_max);
        }
    }
    for pile in start.piles.iter().filter(|p| (p.x, p.y) == (x, y)) {
        s.push_str("\n\nItems:");
        for item in &pile.items {
            let indent = "    ".repeat(item.depth as usize + 1);
            let _ = write!(s, "\n{indent}{}", name(&g.item_names, item.kind));
            if matches!(item.kind, 51..=60) {
                let _ = write!(s, " ({} rounds)", item.value);
            }
        }
    }
    for body in g.maps[level].bodies.iter().filter(|b| (b.x, b.y) == (x, y)) {
        if let Some(c) = g.talk.get(&body.code) {
            let _ = write!(
                s,
                "\n\nSomeone to talk to: {} ({}). See the Speakers tab.",
                speaker_name(c),
                c.faction
            );
        }
    }
    s
}

pub fn speaker_name(c: &Conversation) -> &str {
    c.name.unwrap_or("Unnamed")
}

/// What is known of each party, from what its members say.
fn about(faction: &str) -> &'static str {
    match faction {
        "German expedition" => {
            "Sent by a university in Munich to Mexico in 1938, as their leader Muller puts it, \
             on an archaeological expedition."
        }
        "Your team" => "The soldiers you came with, carrying the bomb.",
        "Javier’s treasure hunters" => {
            "Six men led by Javier, looking for a sealed vial with maps copied from the Germans \
             forty years before. The scripts are tagged “cubn”, which suggests Cubans."
        }
        _ => "",
    }
}

pub fn speaker(g: &Game, place: Place) -> String {
    let Some(c) = g.talk.get(&place.code) else {
        return String::new();
    };
    let mut s = format!(
        "{}\n{}\n{}, square {}, {}\n\n{}",
        speaker_name(c),
        c.faction,
        g.maps[place.level].name,
        place.x,
        place.y,
        about(c.faction)
    );
    let note = |when: &Option<String>| match when {
        Some(w) => format!(" ({w})"),
        None => String::new(),
    };
    // Random alternatives for one answer are separated by "or".
    let quoted = |lines: &[String]| {
        let lines: Vec<String> = lines.iter().map(|l| format!("“{l}”")).collect();
        lines.join("\nor ")
    };
    for g in &c.greetings {
        let _ = write!(s, "\n\nGreeting{}\n{}", note(&g.when), quoted(&g.lines));
    }
    for r in &c.replies {
        let words = r.words.join(", ");
        let _ = write!(s, "\n\n▸ {words}{}\n{}", note(&r.when), quoted(&r.lines));
    }
    if !c.otherwise.is_empty() {
        let _ = write!(s, "\n\n▸ anything else\n{}", quoted(&c.otherwise));
    }
    if !c.unused.is_empty() {
        let lines = quoted(&c.unused);
        let _ = write!(s, "\n\nIn the script, but never triggered\n{lines}");
    }
    s
}

pub fn level(g: &Game, level: usize) -> String {
    let (map, start) = (&g.maps[level], &g.start.levels[level]);
    let hp: u32 = start.monsters.iter().map(|m| m.hp as u32).sum();
    let mut s = format!("{}\n\n{} monsters, {hp} hp", map.name, start.monsters.len());
    let mut count = BTreeMap::new();
    for m in &start.monsters {
        *count.entry(name(&g.monster_names, m.kind)).or_insert(0) += 1;
    }
    for (n, c) in count {
        let _ = write!(s, "\n    {c} × {n}");
    }
    s.push_str("\n\nNew monsters, chance per step:");
    if map.spawns.is_empty() {
        s.push_str(" none listed");
    }
    for spawn in &map.spawns {
        let _ = write!(
            s,
            "\n    {:.1}% {}",
            spawn.weight as f32 * 100.0 / 256.0,
            name(&g.monster_names, spawn.monster)
        );
    }
    let mut items = BTreeMap::new();
    for item in start.piles.iter().flat_map(|p| &p.items) {
        *items.entry(name(&g.item_names, item.kind)).or_insert(0) += 1;
    }
    s.push_str("\n\nItems in floor piles:");
    for (n, c) in items {
        let _ = write!(s, "\n    {c} × {n}");
    }
    if !start.unlinked.is_empty() {
        let _ = write!(
            s,
            "\n\n{} item records are in use but not in any floor pile. What holds them is unknown.",
            start.unlinked.len()
        );
    }
    let saves = (0..SIZE * SIZE)
        .filter(|i| map.feature(i % SIZE, i / SIZE) == Feature::SaveRune)
        .count();
    let _ = write!(s, "\n\nSave runes: {saves}");
    let _ = write!(s, "\nBodies to talk to: {}", map.bodies.len());
    s
}

pub fn game(g: &Game) -> String {
    let monsters: Vec<_> = g.start.levels.iter().flat_map(|l| &l.monsters).collect();
    let hp: u32 = monsters.iter().map(|m| m.hp as u32).sum();
    let ammo = g.ammo_damage();
    let unused: usize = g.talk.values().map(|c| c.unused.len()).sum();
    format!(
        "Whole game\n\nYou start with {} of {} health.\n\n{} monsters placed at the start, {hp} hp.\n\
         Ammunition in floor piles: {ammo} damage ({:.0}% of that).\n\n\
         Assumes every round hits, at base damage before your skill adjustment. \
         Leaves out crystals (they recharge), the knife, monsters that appear later, \
         and items not in a floor pile. You do not have to kill everything.\n\n\
         Talking to the dead\n\n\
         Each speaker is a small program that remembers what it has been told. \
         Keywords are matched loosely: a typed word that shares 81% of its letters, in order, \
         counts, so “mullet” passes for “muller”.\n\n\
         {unused} written lines appear never to be heard: nothing leads to them, or they wait \
         on a memory that is never set. Several are greetings for a return visit, \
         apparently lost to a scripting bug. They are listed under each speaker.",
        g.start.health,
        g.start.max_health,
        monsters.len(),
        ammo as f32 * 100.0 / hp as f32,
    )
}

/// A level's line in the list.
pub fn level_label(g: &Game, level: usize) -> String {
    format!("{level}. {}", g.maps[level].name)
}
