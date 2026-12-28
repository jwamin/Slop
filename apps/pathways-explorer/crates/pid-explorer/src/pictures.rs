//! Turning the game's sprites into things GTK and cairo can draw.
use gtk::{cairo, gdk, glib, prelude::*};
use pid_data::{maps::TILE_SET, shapes::Sprite, Game};
use std::{collections::HashMap, rc::Rc};

/// Enlarges with hard edges; GTK's own scaling would blur pixel art.
fn texture(s: &Sprite, scale: usize) -> gdk::MemoryTexture {
    let (w, h) = (s.width * scale, s.height * scale);
    let mut out = Vec::with_capacity(w * h * 4);
    for y in 0..h {
        for x in 0..w {
            let at = ((y / scale) * s.width + x / scale) * 4;
            out.extend_from_slice(&s.rgba[at..at + 4]);
        }
    }
    gdk::MemoryTexture::new(
        w as i32,
        h as i32,
        gdk::MemoryFormat::R8g8b8a8,
        &glib::Bytes::from_owned(out),
        w * 4,
    )
}

fn surface(s: &Sprite) -> Result<cairo::ImageSurface, cairo::Error> {
    let mut data = Vec::with_capacity(s.rgba.len());
    for p in s.rgba.chunks_exact(4) {
        // Alpha is 0 or 255, so this is also the premultiplied form.
        let argb = u32::from_be_bytes([p[3], p[0], p[1], p[2]]);
        data.extend(argb.to_ne_bytes());
    }
    let (w, h) = (s.width as i32, s.height as i32);
    cairo::ImageSurface::create_for_data(data, cairo::Format::ARgb32, w, h, w * 4)
        .map_err(|_| cairo::Error::InvalidFormat)
}

/// Draws a picture to fit a map square.
fn fit(
    cr: &cairo::Context,
    image: &cairo::ImageSurface,
    square: (usize, usize),
    cell: f64,
) -> Result<(), cairo::Error> {
    let (w, h) = (image.width() as f64, image.height() as f64);
    let scale = (cell - 2.0) / w.max(h);
    cr.save()?;
    cr.translate(
        square.0 as f64 * cell + (cell - w * scale) / 2.0,
        square.1 as f64 * cell + (cell - h * scale) / 2.0,
    );
    cr.scale(scale, scale);
    cr.set_source_surface(image, 0.0, 0.0)?;
    cr.paint()?;
    cr.restore()
}

/// Pictures used on the map, decoded once.
pub struct Images {
    items: HashMap<u16, cairo::ImageSurface>,
    monsters: HashMap<(usize, usize), cairo::ImageSurface>,
    tiles: Vec<Option<cairo::ImageSurface>>,
}

impl Images {
    pub fn new(game: &Game) -> Self {
        let mut items = HashMap::new();
        let mut monsters = HashMap::new();
        for (level, start) in game.start.levels.iter().enumerate() {
            for (i, m) in start.monsters.iter().enumerate() {
                if let Some(image) = game.monster_sprite(m).and_then(|s| surface(&s).ok()) {
                    monsters.insert((level, i), image);
                }
            }
            for item in start.piles.iter().flat_map(|p| &p.items) {
                if let Some(image) = game.item_sprite(item.kind).and_then(|s| surface(&s).ok()) {
                    items.insert(item.kind, image);
                }
            }
        }
        let tiles = (0..game.shapes.len(TILE_SET))
            .map(|i| {
                let sprite = game.shapes.sprite(TILE_SET, i, 0)?;
                surface(&sprite).ok()
            })
            .collect();
        Images {
            items,
            monsters,
            tiles,
        }
    }

    /// Fills a map square with one of the game's own map tiles.
    pub fn tile(
        &self,
        cr: &cairo::Context,
        tile: usize,
        square: (usize, usize),
        cell: f64,
    ) -> Result<(), cairo::Error> {
        let Some(Some(image)) = self.tiles.get(tile) else {
            return Ok(());
        };
        cr.save()?;
        cr.translate(square.0 as f64 * cell, square.1 as f64 * cell);
        cr.scale(cell / image.width() as f64, cell / image.height() as f64);
        cr.set_source_surface(image, 0.0, 0.0)?;
        cr.source().set_filter(cairo::Filter::Nearest);
        cr.rectangle(0.0, 0.0, image.width() as f64, image.height() as f64);
        cr.fill()?;
        cr.restore()
    }

    pub fn item(
        &self,
        cr: &cairo::Context,
        kind: u16,
        square: (usize, usize),
        cell: f64,
    ) -> Result<(), cairo::Error> {
        match self.items.get(&kind) {
            Some(image) => fit(cr, image, square, cell),
            None => Ok(()),
        }
    }

    pub fn monster(
        &self,
        cr: &cairo::Context,
        level: usize,
        index: usize,
        square: (usize, usize),
        cell: f64,
    ) -> Result<(), cairo::Error> {
        match self.monsters.get(&(level, index)) {
            Some(image) => fit(cr, image, square, cell),
            None => Ok(()),
        }
    }
}

pub fn flow() -> gtk::FlowBox {
    gtk::FlowBox::builder()
        .selection_mode(gtk::SelectionMode::None)
        .max_children_per_line(6)
        .valign(gtk::Align::Start)
        .build()
}

fn captioned(sprite: &Sprite, scale: usize, caption: &str) -> gtk::Box {
    let picture = gtk::Picture::for_paintable(&texture(sprite, scale));
    picture.set_can_shrink(false);
    picture.set_halign(gtk::Align::Center);
    picture.set_valign(gtk::Align::End);
    picture.set_vexpand(true);
    let cell = gtk::Box::new(gtk::Orientation::Vertical, 2);
    cell.append(&picture);
    cell.append(&gtk::Label::new(Some(caption)));
    cell
}

/// Fills the strip above the text on the square page.
pub fn square(flow: &gtk::FlowBox, game: &Game, level: usize, square: Option<(usize, usize)>) {
    flow.remove_all();
    let Some(at) = square else { return };
    let start = &game.start.levels[level];
    let name = |names: &[String], i: u16| names.get(i as usize).cloned().unwrap_or_default();
    for m in start.monsters.iter().filter(|m| (m.x, m.y) == at) {
        if let Some(s) = game.monster_sprite(m) {
            flow.insert(&captioned(&s, 1, &name(&game.monster_names, m.kind)), -1);
        }
    }
    for pile in start.piles.iter().filter(|p| (p.x, p.y) == at) {
        for item in &pile.items {
            if let Some(s) = game.item_sprite(item.kind) {
                flow.insert(&captioned(&s, 2, &name(&game.item_names, item.kind)), -1);
            }
        }
    }
}

/// Every plain picture in the game, one set at a time.
pub fn gallery(game: Rc<Game>) -> gtk::Box {
    let sets: Vec<u8> = game.shapes.sets().collect();
    let labels: Vec<String> = sets.iter().map(|s| format!("Picture set {s}")).collect();
    let labels: Vec<&str> = labels.iter().map(String::as_str).collect();
    let choose = gtk::DropDown::from_strings(&labels);
    let grid = flow();

    let fill = {
        let grid = grid.clone();
        move |index: u32| {
            grid.remove_all();
            let Some(&set) = sets.get(index as usize) else {
                return;
            };
            for shape in 0..game.shapes.len(set) {
                if let Some(s) = game.shapes.sprite(set, shape, 0) {
                    grid.insert(&captioned(&s, 1, &shape.to_string()), -1);
                }
            }
        }
    };
    fill(0);
    choose.connect_selected_notify(move |c| fill(c.selected()));

    let scroll = gtk::ScrolledWindow::builder()
        .child(&grid)
        .vexpand(true)
        .width_request(320)
        .build();
    let page = gtk::Box::new(gtk::Orientation::Vertical, 4);
    page.append(&choose);
    page.append(&scroll);
    page
}
