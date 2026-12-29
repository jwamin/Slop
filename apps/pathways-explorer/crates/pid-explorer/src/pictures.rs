//! Turning the game's pictures into things GTK and cairo can draw.
use gtk::{cairo, gdk, glib, prelude::*};
use pid_data::{shapes::Sprite, Game};
use pid_view::{
    map::{self, Mark},
    pictures::{self, Art, Captioned},
};
use std::{
    cell::RefCell,
    collections::{hash_map::Entry, HashMap},
    rc::Rc,
};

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

/// Draws a picture in its place on a map square.
fn fit(
    cr: &cairo::Context,
    image: &cairo::ImageSurface,
    square: (usize, usize),
    cell: f64,
) -> Result<(), cairo::Error> {
    let (w, h) = (image.width(), image.height());
    let to = map::fit(square, w as usize, h as usize);
    cr.save()?;
    cr.translate(to.x * cell, to.y * cell);
    cr.scale(to.w * cell / w as f64, to.h * cell / h as f64);
    cr.set_source_surface(image, 0.0, 0.0)?;
    cr.paint()?;
    cr.restore()
}

/// Pictures used on the map, each made once.
pub struct Images {
    marks: HashMap<Art, cairo::ImageSurface>,
    /// Made when a level is first shown.
    levels: RefCell<HashMap<usize, cairo::ImageSurface>>,
}

impl Images {
    pub fn new(game: &Game) -> Self {
        let mut marks = HashMap::new();
        for level in 0..game.start.levels.len() {
            for art in map::marks(game, level).iter().filter_map(|m| m.art) {
                if let Entry::Vacant(slot) = marks.entry(art) {
                    let made = pictures::sprite(game, art).and_then(|s| surface(&s).ok());
                    if let Some(image) = made {
                        slot.insert(image);
                    }
                }
            }
        }
        Images {
            marks,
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
            Entry::Vacant(slot) => {
                match map::level_picture(game, level).and_then(|s| surface(&s).ok()) {
                    Some(image) => slot.insert(image),
                    None => return Ok(()),
                }
            }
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

    /// Paints a mark's picture, if it has one.
    pub fn mark(&self, cr: &cairo::Context, mark: &Mark, cell: f64) -> Result<(), cairo::Error> {
        match mark.art.and_then(|art| self.marks.get(&art)) {
            Some(image) => fit(cr, image, mark.square, cell),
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

fn captioned(game: &Game, picture: Captioned) -> Option<gtk::Box> {
    let sprite = pictures::sprite(game, picture.art)?;
    let shown = gtk::Picture::for_paintable(&texture(sprite));
    shown.set_can_shrink(false);
    shown.set_halign(gtk::Align::Center);
    shown.set_valign(gtk::Align::End);
    shown.set_vexpand(true);
    let cell = gtk::Box::new(gtk::Orientation::Vertical, 2);
    cell.append(&shown);
    cell.append(&gtk::Label::new(Some(&picture.caption)));
    Some(cell)
}

/// Fills the strip above the text on the square page.
pub fn square(flow: &gtk::FlowBox, game: &Game, level: usize, square: Option<(usize, usize)>) {
    flow.remove_all();
    let Some((x, y)) = square else { return };
    for picture in pictures::square(game, level, x, y) {
        if let Some(cell) = captioned(game, picture) {
            flow.insert(&cell, -1);
        }
    }
}

/// Every plain picture in the game, one set at a time.
pub fn gallery(game: Rc<Game>) -> gtk::Box {
    let sets = pictures::sets(&game);
    let labels: Vec<&str> = sets.iter().map(|s| s.label.as_str()).collect();
    let choose = gtk::DropDown::from_strings(&labels);
    let grid = flow();

    let fill = {
        let grid = grid.clone();
        move |index: u32| {
            grid.remove_all();
            let Some(set) = sets.get(index as usize) else {
                return;
            };
            for picture in set.pictures() {
                if let Some(cell) = captioned(&game, picture) {
                    grid.insert(&cell, -1);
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
