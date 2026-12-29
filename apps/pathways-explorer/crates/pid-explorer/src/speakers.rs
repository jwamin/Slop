//! The Speakers tab: the dead, by faction, and what each one says.
use crate::text;
use gtk::prelude::*;
use pid_data::Game;
use std::rc::Rc;

#[derive(Clone, Copy)]
pub struct Place {
    pub level: usize,
    pub x: usize,
    pub y: usize,
    pub code: u8,
}

#[derive(Clone)]
pub struct Speakers {
    pub widget: gtk::Box,
    list: gtk::ListBox,
    /// In the order of the list's rows.
    places: Rc<Vec<Place>>,
}

impl Speakers {
    /// `chosen` is told where a speaker lies whenever one is picked.
    pub fn new(game: Rc<Game>, chosen: impl Fn(Place) + 'static) -> Self {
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
        let places = Rc::new(places);

        let list = gtk::ListBox::new();
        for p in places.iter() {
            let row = gtk::Label::builder()
                .label(format!(
                    "{}  ·  {}",
                    text::speaker_name(&game.talk[&p.code]),
                    game.maps[p.level].name
                ))
                .xalign(0.0)
                .ellipsize(gtk::pango::EllipsizeMode::End)
                .margin_start(16)
                .margin_end(8)
                .build();
            list.append(&row);
        }
        list.set_header_func({
            let (game, places) = (game.clone(), places.clone());
            move |row, before| {
                let faction =
                    |r: &gtk::ListBoxRow| game.talk[&places[r.index() as usize].code].faction;
                let new = before.is_none_or(|b| faction(b) != faction(row));
                let header = new.then(|| {
                    let count = places
                        .iter()
                        .filter(|p| game.talk[&p.code].faction == faction(row))
                        .count();
                    gtk::Label::builder()
                        .label(format!("<b>{} ({count})</b>", faction(row)))
                        .use_markup(true)
                        .xalign(0.0)
                        .margin_start(6)
                        .margin_top(6)
                        .build()
                });
                row.set_header(header.as_ref());
            }
        });

        let label = gtk::Label::builder()
            .xalign(0.0)
            .yalign(0.0)
            .wrap(true)
            .selectable(true)
            .label("Pick someone, or click a body on the map.")
            .margin_start(10)
            .margin_end(10)
            .margin_top(10)
            .build();
        let scroll = |child: &gtk::Widget| {
            gtk::ScrolledWindow::builder()
                .child(child)
                .hscrollbar_policy(gtk::PolicyType::Never)
                .vexpand(true)
                .build()
        };
        let words = scroll(label.upcast_ref());
        let split = gtk::Paned::builder()
            .orientation(gtk::Orientation::Vertical)
            .start_child(&scroll(list.upcast_ref()))
            .end_child(&words)
            .position(260)
            .vexpand(true)
            .build();
        let widget = gtk::Box::new(gtk::Orientation::Vertical, 0);
        widget.set_width_request(320);
        widget.append(&split);

        list.connect_row_selected({
            let (places, words) = (places.clone(), words.clone());
            move |_, row| {
                let Some(row) = row else { return };
                let place = places[row.index() as usize];
                label.set_label(&text::speaker(&game, place));
                words.vadjustment().set_value(0.0);
                chosen(place);
            }
        });

        Speakers {
            widget,
            list,
            places,
        }
    }

    pub fn select(&self, code: u8) {
        if let Some(i) = self.places.iter().position(|p| p.code == code) {
            self.list
                .select_row(self.list.row_at_index(i as i32).as_ref());
        }
    }
}
