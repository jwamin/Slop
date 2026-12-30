use pid_view::{map, pictures, speakers};
use std::path::PathBuf;

fn game() -> Option<pid_data::Game> {
    let Some(app) = std::env::var_os("PID_APP") else {
        eprintln!("skipped: set PID_APP to the .app directory");
        return None;
    };
    Some(pid_data::load(&PathBuf::from(app)).expect("load"))
}

#[test]
fn the_icon_is_the_device_on_a_rounded_tile() {
    let Some(app) = std::env::var_os("PID_APP") else {
        return;
    };
    let game = pid_data::load(app.as_ref()).unwrap();
    let icon = pid_view::icon::icon(&game).unwrap();
    assert_eq!((icon.width, icon.height), (256, 256));
    let pixel = |x: usize, y: usize| &icon.rgba[(y * 256 + x) * 4..][..4];
    assert_eq!(pixel(0, 0)[3], 0);
    assert_eq!(pixel(128, 128)[3], 255);
    assert_ne!(pixel(128, 128), pixel(128, 16), "the picture is missing");
}

#[test]
fn speakers_by_faction() {
    let Some(g) = game() else { return };
    let places = speakers::places(&g);
    assert_eq!(places.len(), 28);
    let mut headings: Vec<String> = places
        .iter()
        .map(|p| speakers::heading(&g, &places, speakers::faction(&g, *p)))
        .collect();
    headings.dedup();
    assert_eq!(
        headings,
        [
            "German expedition (18)",
            "Javier’s treasure hunters (3)",
            "Your team (7)"
        ]
    );
}

#[test]
fn one_mark_per_monster_and_pile_items_first() {
    let Some(g) = game() else { return };
    for (level, start) in g.start.levels.iter().enumerate() {
        let layers: Vec<_> = map::marks(&g, level).iter().map(|m| m.layer).collect();
        let mut expected = vec![map::Layer::Items; start.piles.len()];
        expected.resize(
            start.piles.len() + start.monsters.len(),
            map::Layer::Monsters,
        );
        assert_eq!(layers, expected, "level {level}");
    }
}

#[test]
fn every_marked_thing_has_a_picture() {
    let Some(g) = game() else { return };
    for level in 0..g.maps.len() {
        for art in map::marks(&g, level).iter().filter_map(|m| m.art) {
            assert!(pictures::sprite(&g, art).is_some(), "{art:?}");
        }
    }
}

#[test]
fn unnamed_types_are_captioned_by_number() {
    let Some(mut g) = game() else { return };
    let start = &g.start.levels[0];
    let monster = &start.monsters[0];
    let (x, y, kind) = (monster.x, monster.y, monster.kind);
    let pile = start.piles.iter().find(|p| !p.items.is_empty()).unwrap();
    let (ix, iy, item) = (pile.x, pile.y, pile.items[0].kind);
    // An empty name and a missing one.
    g.monster_names[kind as usize].clear();
    g.item_names.clear();
    let has = |x, y, caption: String| {
        let strip = pictures::square(&g, 0, x, y);
        assert!(strip.iter().any(|p| p.caption == caption), "{caption}");
    };
    has(x, y, format!("unnamed type {kind}"));
    has(ix, iy, format!("unnamed type {item}"));
}

#[test]
fn level_pictures_are_1024_square() {
    let Some(g) = game() else { return };
    assert_eq!(g.maps.len(), 25);
    for level in 0..g.maps.len() {
        let p = map::level_picture(&g, level).expect("picture");
        assert_eq!((p.width, p.height), (1024, 1024));
    }
}

#[test]
fn pictures_fit_inside_their_square() {
    let r = map::fit((3, 4), 40, 20);
    assert!((r.x - 3.05).abs() < 1e-9 && (r.w - 0.9).abs() < 1e-9);
    assert!((r.y - 4.275).abs() < 1e-9 && (r.h - 0.45).abs() < 1e-9);
}
