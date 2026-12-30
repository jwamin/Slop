//! Writes everything the web page shows, as JSON and PNG, into a folder.
//!
//! The output is the game's own data, so keep it as private as the game.
mod images;

use images::{at, Images};
use pid_data::{maps::SIZE, Game};
use pid_view::{
    map::{self, Layer},
    pictures::{self, Captioned},
    speakers, text, ui,
};
use serde_json::{json, Map, Value};
use std::{
    ffi::OsString,
    fs, io,
    path::{Path, PathBuf},
    process::ExitCode,
};

fn main() -> ExitCode {
    let args: Vec<OsString> = std::env::args_os().skip(1).collect();
    let result = match args.as_slice() {
        [flag, app, file] if flag == "--icon" => icon(&PathBuf::from(app), &PathBuf::from(file)),
        [app, out] => export(&PathBuf::from(app), &PathBuf::from(out)),
        _ => {
            eprintln!(
                "usage: pid-export <Pathways Into Darkness.app> <empty output folder>\n       \
                 pid-export --icon <Pathways Into Darkness.app> <icon.png>"
            );
            return ExitCode::from(2);
        }
    };
    match result {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("pid-export: {e}");
            ExitCode::FAILURE
        }
    }
}

fn icon(app: &Path, file: &Path) -> pid_data::Result<()> {
    let game = pid_data::load(&pid_view::app_in(app))?;
    write_icon(&game, file)
}

fn write_icon(game: &Game, file: &Path) -> pid_data::Result<()> {
    let icon = pid_view::icon::icon(game)
        .ok_or_else(|| pid_data::Error::Format("the icon's picture is missing".into()))?;
    images::save(&icon, file)
}

fn export(app: &Path, out: &Path) -> pid_data::Result<()> {
    match fs::read_dir(out) {
        Ok(mut entries) => {
            if entries.next().is_some() {
                let m = format!("{} is not empty", out.display());
                return Err(pid_data::Error::Format(m));
            }
        }
        Err(e) if e.kind() == io::ErrorKind::NotFound => {}
        Err(e) => return Err(at(out)(e)),
    }
    // Before creating anything, so that a bad path leaves nothing behind.
    let game = pid_data::load(&pid_view::app_in(app))?;
    let mut images = Images::new(&game, out)?;
    write_icon(&game, &out.join("icon.png"))?;
    let levels = out.join("levels");
    fs::create_dir(&levels).map_err(at(&levels))?;
    for level in 0..game.maps.len() {
        let data = level_data(&game, level, &mut images)?;
        write(&levels.join(format!("{level}.json")), &data)?;
    }
    write(&out.join("index.json"), &index(&game, &mut images)?)
}

fn write(path: &Path, value: &Value) -> pid_data::Result<()> {
    let bytes = serde_json::to_vec(value).map_err(io::Error::from)?;
    fs::write(path, bytes).map_err(at(path))
}

fn captioned(images: &mut Images, list: Vec<Captioned>) -> pid_data::Result<Vec<Value>> {
    let mut out = Vec::new();
    for picture in list {
        if let Some(image) = images.art(picture.art)? {
            out.push(json!({ "src": image.src, "caption": picture.caption }));
        }
    }
    Ok(out)
}

fn index(game: &Game, images: &mut Images) -> pid_data::Result<Value> {
    let levels: Vec<Value> = (0..game.maps.len())
        .map(|i| json!({ "label": text::level_label(game, i), "text": text::level(game, i) }))
        .collect();
    let places = speakers::places(game);
    let groups: Vec<Value> = places
        .chunk_by(|a, b| speakers::faction(game, *a) == speakers::faction(game, *b))
        .map(|group| {
            let rows: Vec<Value> = group
                .iter()
                .map(|&p| {
                    json!({
                        "label": speakers::label(game, p),
                        "level": p.level,
                        "x": p.x,
                        "y": p.y,
                        "text": text::speaker(game, p),
                    })
                })
                .collect();
            let faction = speakers::faction(game, group[0]);
            json!({ "heading": speakers::heading(game, &places, faction), "rows": rows })
        })
        .collect();
    let mut sets = Vec::new();
    for set in pictures::sets(game) {
        let shown = captioned(images, set.pictures().collect())?;
        sets.push(json!({ "label": set.label, "pictures": shown }));
    }
    Ok(json!({
        "ui": {
            "tab_square": ui::TAB_SQUARE,
            "tab_speakers": ui::TAB_SPEAKERS,
            "tab_level": ui::TAB_LEVEL,
            "tab_game": ui::TAB_GAME,
            "tab_pictures": ui::TAB_PICTURES,
            "monsters": ui::MONSTERS,
            "items": ui::ITEMS,
            "map_note": ui::MAP_NOTE,
            "pick_square": ui::PICK_SQUARE,
            "pick_speaker": ui::PICK_SPEAKER,
        },
        "zoom": {
            "min": map::ZOOM_MIN,
            "max": map::ZOOM_MAX,
            "step": map::ZOOM_STEP,
            "start": map::ZOOM_START,
            "pictures_from": map::PICTURES_FROM,
        },
        "game": text::game(game),
        "levels": levels,
        "speakers": groups,
        "sets": sets,
    }))
}

fn level_data(game: &Game, level: usize, images: &mut Images) -> pid_data::Result<Value> {
    let picture = map::level_picture(game, level)
        .ok_or_else(|| pid_data::Error::Format(format!("level {level} has no map picture")))?;
    let picture = images.write(&picture)?;

    let mut squares = Vec::with_capacity(SIZE * SIZE);
    let mut shown = Map::new();
    for y in 0..SIZE {
        for x in 0..SIZE {
            squares.push(text::square(game, level, x, y));
            let list = captioned(images, pictures::square(game, level, x, y))?;
            if !list.is_empty() {
                shown.insert(format!("{x},{y}"), list.into());
            }
        }
    }

    let mut marks = Vec::new();
    for mark in map::marks(game, level) {
        let image = match mark.art {
            Some(art) => images.art(art)?,
            None => None,
        };
        let picture = image.map(|i| {
            let r = map::fit(mark.square, i.width, i.height);
            json!({ "src": i.src, "x": r.x, "y": r.y, "w": r.w, "h": r.h })
        });
        let (r, g, b) = mark.dot.colour;
        let byte = |c: f64| (c * 255.0).round() as u8;
        marks.push(json!({
            "layer": match mark.layer {
                Layer::Items => "items",
                Layer::Monsters => "monsters",
            },
            "dot": {
                "x": mark.dot.x,
                "y": mark.dot.y,
                "r": mark.dot.r,
                "colour": format!("#{:02x}{:02x}{:02x}", byte(r), byte(g), byte(b)),
            },
            "picture": picture,
        }));
    }

    Ok(json!({
        "picture": picture,
        "squares": squares,
        "pictures": shown,
        "marks": marks,
    }))
}
