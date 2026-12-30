//! The PNG files of an export, each written once.
use pid_data::{shapes::Sprite, Game};
use pid_view::pictures::{self, Art};
use std::{
    collections::HashMap,
    fs, io,
    path::{Path, PathBuf},
};

const FOLDER: &str = "img";

#[derive(Clone)]
pub struct Image {
    /// Relative to the output folder.
    pub src: String,
    pub width: usize,
    pub height: usize,
}

/// Says which file or folder could not be written.
pub fn at(path: &Path) -> impl FnOnce(io::Error) -> pid_data::Error + '_ {
    move |e| pid_data::Error::Format(format!("{}: {e}", path.display()))
}

pub struct Images<'a> {
    game: &'a Game,
    out: PathBuf,
    /// Saves upscaling a picture again.
    by_art: HashMap<Art, Option<Image>>,
    /// Different names can be the same picture.
    by_png: HashMap<Vec<u8>, String>,
}

impl<'a> Images<'a> {
    pub fn new(game: &'a Game, out: &Path) -> pid_data::Result<Self> {
        let folder = out.join(FOLDER);
        fs::create_dir_all(&folder).map_err(at(&folder))?;
        Ok(Images {
            game,
            out: out.to_path_buf(),
            by_art: HashMap::new(),
            by_png: HashMap::new(),
        })
    }

    /// `None` if there is no picture to show.
    pub fn art(&mut self, art: Art) -> pid_data::Result<Option<Image>> {
        if let Some(known) = self.by_art.get(&art) {
            return Ok(known.clone());
        }
        let image = match pictures::sprite(self.game, art) {
            Some(s) => Some(Image {
                width: s.width,
                height: s.height,
                src: self.write(&s)?,
            }),
            None => None,
        };
        self.by_art.insert(art, image.clone());
        Ok(image)
    }

    /// Returns the file's path relative to the output folder.
    pub fn write(&mut self, sprite: &Sprite) -> pid_data::Result<String> {
        let png = encode(sprite).map_err(io::Error::other)?;
        if let Some(src) = self.by_png.get(&png) {
            return Ok(src.clone());
        }
        let src = format!("{FOLDER}/{}.png", self.by_png.len());
        let path = self.out.join(&src);
        fs::write(&path, &png).map_err(at(&path))?;
        self.by_png.insert(png, src.clone());
        Ok(src)
    }
}

/// Writes one picture to a file of the caller's choosing.
pub fn save(sprite: &Sprite, path: &Path) -> pid_data::Result<()> {
    let png = encode(sprite).map_err(io::Error::other)?;
    fs::write(path, png).map_err(at(path))
}

fn encode(sprite: &Sprite) -> Result<Vec<u8>, png::EncodingError> {
    let mut out = Vec::new();
    let mut encoder = png::Encoder::new(&mut out, sprite.width as u32, sprite.height as u32);
    encoder.set_color(png::ColorType::Rgba);
    encoder.set_depth(png::BitDepth::Eight);
    let mut writer = encoder.write_header()?;
    writer.write_image_data(&sprite.rgba)?;
    writer.finish()?;
    Ok(out)
}
