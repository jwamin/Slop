use std::path::PathBuf;

fn game() -> Option<pid_data::Game> {
    let Some(app) = std::env::var_os("PID_APP") else {
        eprintln!("skipped: set PID_APP to the .app directory");
        return None;
    };
    Some(pid_data::load(&PathBuf::from(app)).expect("load"))
}

#[test]
fn census() {
    let Some(g) = game() else { return };
    assert_eq!(g.maps.len(), 25);
    assert_eq!((g.start.health, g.start.max_health), (60, 60));
    let monsters: Vec<_> = g.start.levels.iter().flat_map(|l| &l.monsters).collect();
    assert_eq!(monsters.len(), 1218);
    assert_eq!(monsters.iter().map(|m| m.hp as u32).sum::<u32>(), 221_825);
}

#[test]
fn ammunition() {
    let Some(g) = game() else { return };
    let magazines = |kind| {
        g.start
            .levels
            .iter()
            .flat_map(|l| &l.piles)
            .flat_map(|p| &p.items)
            .filter(|i| i.kind == kind)
            .count()
    };
    assert_eq!((magazines(51), magazines(52)), (157, 26));
    assert_eq!(g.ammo_damage(), 95_435);
    let unlinked: usize = g.start.levels.iter().map(|l| l.unlinked.len()).sum();
    println!("unlinked item records: {unlinked}");
}

#[test]
fn every_body_has_something_to_say() {
    let Some(g) = game() else { return };
    let mut codes: Vec<u8> = g
        .maps
        .iter()
        .flat_map(|l| &l.bodies)
        .map(|b| b.code)
        .collect();
    codes.sort();
    assert_eq!(codes, (0..28).collect::<Vec<u8>>());
    assert_eq!(g.talk.len(), 28);
    let group = |name| g.talk.values().filter(|c| c.faction == name).count();
    assert_eq!(
        (
            group("German expedition"),
            group("Your team"),
            group("Javier’s treasure hunters")
        ),
        (18, 7, 3)
    );
    for c in g.talk.values() {
        if let Some(name) = c.name {
            let mut lines = c.replies.iter().flat_map(|r| &r.lines);
            assert!(lines.any(|l| l.contains(name)), "{name} never says so");
        }
    }
    let first = &g.talk[&0];
    assert!(first.greetings[0].lines[0].starts_with("WHAT’S HAPPENING?"));
    let reply = |word: &str| {
        let r = first
            .replies
            .iter()
            .find(|r| r.words.iter().any(|w| w == word));
        r.unwrap_or_else(|| panic!("no reply to {word}")).lines[0].clone()
    };
    assert!(reply("name").starts_with("I ... I don’t remember my name."));
    assert!(reply("muller").starts_with("Muller was our captain."));
    assert!(reply("door").starts_with("Muller had some strange musical instrument"));
    // Written for the game, but no keyword leads to it.
    assert!(first
        .unused
        .iter()
        .any(|l| l.starts_with("Nothing, nothing.")));
}

#[test]
fn every_monster_and_item_has_a_picture() {
    let Some(g) = game() else { return };
    for level in &g.start.levels {
        for m in &level.monsters {
            assert!(
                g.monster_sprite(m).is_some(),
                "monster type {} {:#x}",
                m.kind,
                m.descriptor
            );
        }
        for i in level.piles.iter().flat_map(|p| &p.items) {
            assert!(g.item_sprite(i.kind).is_some(), "item type {}", i.kind);
        }
    }
    let twins: Vec<_> = (0..17)
        .filter(|&t| g.tables.monsters[t].colour_table != 0)
        .collect();
    assert_eq!(twins, [12, 13, 15, 16]);
}

#[test]
fn map_tiles_follow_the_features() {
    use pid_data::maps::Feature;
    let Some(g) = game() else { return };
    for level in &g.maps {
        for y in 0..32 {
            for x in 0..32 {
                let tile = level.tile(x, y);
                assert!(g.shapes.sprite(pid_data::maps::TILE_SET, tile, 0).is_some());
                match level.feature(x, y) {
                    Feature::Wall => assert!(tile < 16),
                    Feature::Body => assert!(tile == 23 || tile == 25),
                    Feature::SaveRune => assert_eq!(tile, 24),
                    _ => assert!((16..23).contains(&tile)),
                }
            }
        }
    }
}

#[test]
fn objects_stand_on_open_squares() {
    let Some(g) = game() else { return };
    let mut wrong = Vec::new();
    for (map, level) in g.maps.iter().zip(&g.start.levels) {
        let spots = level.monsters.iter().map(|m| (m.x, m.y));
        for (x, y) in spots.chain(level.piles.iter().map(|p| (p.x, p.y))) {
            if map.is_rock(x, y) {
                wrong.push((map.name.clone(), x, y));
            }
        }
    }
    // One Venemous Skitter on "Don’t Get Poisoned!" is placed this way in the game data.
    // With x and y swapped there would be hundreds, so this also pins the orientation.
    assert_eq!(
        wrong.iter().map(|w| (w.1, w.2)).collect::<Vec<_>>(),
        [(19, 2)],
        "{wrong:?}"
    );
}

#[test]
fn bad_input_is_an_error() {
    assert!(pid_data::maps::parse(&[0; 10]).is_err());
    assert!(pid_data::exe::parse(&[0; 10]).is_err());
    assert!(pid_data::start::parse(&[0; 10], &[]).is_err());
    assert!(pid_data::rsrc::string_list(&[0, 5, 9]).is_err());
}
