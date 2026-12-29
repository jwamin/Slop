//! Turning the game's sprites into things GTK and cairo can draw.
use gtk::{cairo, gdk, glib, prelude::*};
use pid_data::{
    maps::{SIZE, TILE_SET},
    shapes::Sprite,
    start::Placed,
    Game,
};
use std::{
    cell::RefCell,
    collections::{hash_map::Entry, HashMap},
    rc::Rc,
};

/// Doubles a picture `passes` times with xBR, which follows edges in the art
/// instead of turning each pixel into a block.
fn upscale(width: usize, height: usize, rgba: Vec<u8>, passes: u32) -> Sprite {
    let mut block = xbr::Block::new(rgba, width as u32, height as u32);
    for _ in 0..passes {
        block = xbr::x2(block);
    }
    Sprite {
        width: block.width as usize,
        height: block.height as usize,
        rgba: block.bytes,
    }
}

fn texture(s: Sprite) -> gdk::MemoryTexture {
    let (w, h) = (s.width, s.height);
    gdk::MemoryTexture::new(
        w as i32,
        h as i32,
        gdk::MemoryFormat::R8g8b8a8,
        &glib::Bytes::from_owned(s.rgba),
        w * 4,
    )
}

fn surface(s: &Sprite) -> Result<cairo::ImageSurface, cairo::Error> {
    let mut data = Vec::with_capacity(s.rgba.len());
    for p in s.rgba.chunks_exact(4) {
        // Cairo wants colour premultiplied by alpha; upscaled edges are partial.
        let by_alpha = |c: u8| (c as u32 * p[3] as u32 / 255) as u8;
        let argb = u32::from_be_bytes([p[3], by_alpha(p[0]), by_alpha(p[1]), by_alpha(p[2])]);
        data.extend(argb.to_ne_bytes());
    }
    let (w, h) = (s.width as i32, s.height as i32);
    cairo::ImageSurface::create_for_data(data, cairo::Format::ARgb32, w, h, w * 4)
        .map_err(|_| cairo::Error::InvalidFormat)
}

fn smoothed(s: Sprite) -> Option<cairo::ImageSurface> {
    surface(&upscale(s.width, s.height, s.rgba, 1)).ok()
}

/// A level's tiles joined into one picture and then upscaled, so that walls
/// are smoothed across square boundaries.
fn level_picture(game: &Game, level: usize) -> Option<cairo::ImageSurface> {
    const TILE: usize = 8;
    let side = SIZE * TILE;
    let mut rgba = vec![0; side * side * 4];
    for y in 0..SIZE {
        for x in 0..SIZE {
            let tile = game
                .shapes
                .sprite(TILE_SET, game.maps[level].tile(x, y), 0)?;
            if (tile.width, tile.height) != (TILE, TILE) {
                return None;
            }
            for (row, pixels) in tile.rgba.chunks_exact(TILE * 4).enumerate() {
                let at = ((y * TILE + row) * side + x * TILE) * 4;
                rgba[at..at + TILE * 4].copy_from_slice(pixels);
            }
        }
    }
    surface(&upscale(side, side, rgba, 2)).ok()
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

/// Pictures used on the map, each made once.
pub struct Images {
    items: HashMap<u16, cairo::ImageSurface>,
    /// Keyed by monster type and pose.
    monsters: HashMap<(u16, u16), cairo::ImageSurface>,
    /// Made when a level is first shown.
    levels: RefCell<HashMap<usize, cairo::ImageSurface>>,
}

impl Images {
    pub fn new(game: &Game) -> Self {
        let mut items = HashMap::new();
        let mut monsters = HashMap::new();
        for start in &game.start.levels {
            for m in &start.monsters {
                if let Entry::Vacant(slot) = monsters.entry((m.kind, m.descriptor)) {
                    if let Some(image) = game.monster_sprite(m).and_then(smoothed) {
                        slot.insert(image);
                    }
                }
            }
            for item in start.piles.iter().flat_map(|p| &p.items) {
                if let Entry::Vacant(slot) = items.entry(item.kind) {
                    if let Some(image) = game.item_sprite(item.kind).and_then(smoothed) {
                        slot.insert(image);
                    }
                }
            }
        }
        Images {
            items,
            monsters,
            levels: RefCell::default(),
        }
    }

    /// Paints the whole level, `side` pixels square.
    pub fn level(
        &self,
        cr: &cairo::Context,
        game: &Game,
        level: usize,
        side: f64,
    ) -> Result<(), cairo::Error> {
        let mut levels = self.levels.borrow_mut();
        let image = match levels.entry(level) {
            Entry::Occupied(e) => e.into_mut(),
            Entry::Vacant(slot) => match level_picture(game, level) {
                Some(image) => slot.insert(image),
                None => return Ok(()),
            },
        };
        cr.save()?;
        cr.scale(side / image.width() as f64, side / image.height() as f64);
        cr.set_source_surface(&*image, 0.0, 0.0)?;
        // Without this the outermost pixels fade into transparency.
        cr.source().set_extend(cairo::Extend::Pad);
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
        monster: &Placed,
        cell: f64,
    ) -> Result<(), cairo::Error> {
        match self.monsters.get(&(monster.kind, monster.descriptor)) {
            Some(image) => fit(cr, image, (monster.x, monster.y), cell),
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

/// Shows a picture at twice its original size, or as it is if already wide.
fn captioned(sprite: Sprite, caption: &str) -> gtk::Box {
    let passes = u32::from(sprite.width <= 256);
    let sprite = upscale(sprite.width, sprite.height, sprite.rgba, passes);
    let picture = gtk::Picture::for_paintable(&texture(sprite));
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
            flow.insert(&captioned(s, &name(&game.monster_names, m.kind)), -1);
        }
    }
    for pile in start.piles.iter().filter(|p| (p.x, p.y) == at) {
        for item in &pile.items {
            if let Some(s) = game.item_sprite(item.kind) {
                flow.insert(&captioned(s, &name(&game.item_names, item.kind)), -1);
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
                    grid.insert(&captioned(s, &shape.to_string()), -1);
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
