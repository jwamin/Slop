mod pictures;
mod speakers;

use gtk::{cairo, gio, glib, prelude::*};
use pid_data::{maps::SIZE, Game};
use pid_view::{
    map::{self, Layer},
    text, ui,
};
use std::{cell::Cell, f64::consts::TAU, path::PathBuf, rc::Rc};

#[derive(Clone, Copy)]
struct View {
    level: usize,
    square: Option<(usize, usize)>,
    cell: i32,
    monsters: bool,
    items: bool,
}

fn main() -> glib::ExitCode {
    let path = std::env::args_os().nth(1).map(PathBuf::from);
    let app = gtk::Application::builder()
        .application_id("io.github.pathways.Explorer")
        .flags(gio::ApplicationFlags::NON_UNIQUE)
        .build();
    app.connect_activate(move |app| {
        let window = gtk::ApplicationWindow::builder()
            .application(app)
            .title("Pathways Explorer")
            .default_width(1200)
            .default_height(760)
            .build();
        window.present();
        match &path {
            Some(p) => open(&window, p),
            None => choose(&window),
        }
    });
    // The path argument is ours, so GTK is not shown the command line.
    app.run_with_args::<&str>(&[])
}

fn choose(window: &gtk::ApplicationWindow) {
    let dialog = gtk::FileDialog::builder()
        .title("Choose Pathways Into Darkness.app")
        .build();
    let w = window.clone();
    dialog.select_folder(
        Some(window),
        gio::Cancellable::NONE,
        move |result| match result.ok().and_then(|f| f.path()) {
            Some(p) => open(&w, &p),
            None => w.close(),
        },
    );
}

fn open(window: &gtk::ApplicationWindow, path: &std::path::Path) {
    let path = &pid_view::app_in(path);
    match pid_data::load(path) {
        Ok(game) => show(window, Rc::new(game)),
        Err(e) => {
            let label = gtk::Label::builder()
                .label(format!("Could not read {}\n\n{e}", path.display()))
                .wrap(true)
                .build();
            window.set_child(Some(&label));
        }
    }
}

fn page() -> (gtk::ScrolledWindow, gtk::Label) {
    let label = gtk::Label::builder()
        .xalign(0.0)
        .yalign(0.0)
        .wrap(true)
        .selectable(true)
        .margin_start(10)
        .margin_end(10)
        .margin_top(10)
        .build();
    let scroll = gtk::ScrolledWindow::builder()
        .child(&label)
        .width_request(320)
        .hscrollbar_policy(gtk::PolicyType::Never)
        .build();
    (scroll, label)
}

fn show(window: &gtk::ApplicationWindow, game: Rc<Game>) {
    let view = Rc::new(Cell::new(View {
        level: 0,
        square: None,
        cell: map::ZOOM_START,
        monsters: true,
        items: true,
    }));

    let area = gtk::DrawingArea::new();
    let (square_scroll, square_label) = page();
    // Pictures of what is on the square sit above its text.
    let square_pictures = pictures::flow();
    let square_box = gtk::Box::new(gtk::Orientation::Vertical, 6);
    square_scroll.set_child(None::<&gtk::Widget>);
    square_box.append(&square_pictures);
    square_box.append(&square_label);
    square_scroll.set_child(Some(&square_box));
    let images = Rc::new(pictures::Images::new(&game));
    let (level_scroll, level_label) = page();
    let (game_scroll, game_label) = page();
    game_label.set_label(&text::game(&game));

    let refresh: Rc<dyn Fn()> = Rc::new({
        let (game, view, area) = (game.clone(), view.clone(), area.clone());
        let (square_label, level_label) = (square_label.clone(), level_label.clone());
        let square_pictures = square_pictures.clone();
        move || {
            let v = view.get();
            let side = v.cell * SIZE as i32;
            area.set_content_width(side);
            area.set_content_height(side);
            area.queue_draw();
            level_label.set_label(&text::level(&game, v.level));
            pictures::square(&square_pictures, &game, v.level, v.square);
            square_label.set_label(&match v.square {
                Some((x, y)) => text::square(&game, v.level, x, y),
                None => ui::PICK_SQUARE.into(),
            });
        }
    });

    area.set_draw_func({
        let (game, view, images) = (game.clone(), view.clone(), images.clone());
        move |_, cr, _, _| {
            // A cairo error here means the surface is gone; there is nothing to recover.
            let _ = draw(cr, &game, &images, view.get());
        }
    });

    let list = gtk::ListBox::new();
    for i in 0..game.maps.len() {
        let row = gtk::Label::builder()
            .label(text::level_label(&game, i))
            .xalign(0.0)
            .margin_start(8)
            .margin_end(8)
            .build();
        list.append(&row);
    }
    list.connect_row_selected({
        let (view, refresh) = (view.clone(), refresh.clone());
        move |_, row| {
            if let Some(row) = row {
                view.set(View {
                    level: row.index() as usize,
                    square: None,
                    ..view.get()
                });
                refresh();
            }
        }
    });

    let bar = gtk::Box::new(gtk::Orientation::Horizontal, 8);
    for (label, step) in [("−", -map::ZOOM_STEP), ("+", map::ZOOM_STEP)] {
        let button = gtk::Button::with_label(label);
        let (view, refresh) = (view.clone(), refresh.clone());
        button.connect_clicked(move |_| {
            let v = view.get();
            view.set(View {
                cell: (v.cell + step).clamp(map::ZOOM_MIN, map::ZOOM_MAX),
                ..v
            });
            refresh();
        });
        bar.append(&button);
    }
    for (label, set) in [
        (
            ui::MONSTERS,
            (|v, on| v.monsters = on) as fn(&mut View, bool),
        ),
        (ui::ITEMS, |v, on| v.items = on),
    ] {
        let check = gtk::CheckButton::with_label(label);
        check.set_active(true);
        let (view, refresh) = (view.clone(), refresh.clone());
        check.connect_toggled(move |c| {
            let mut v = view.get();
            set(&mut v, c.is_active());
            view.set(v);
            refresh();
        });
        bar.append(&check);
    }
    bar.append(&gtk::Label::new(Some(ui::MAP_NOTE)));

    let map_scroll = gtk::ScrolledWindow::builder()
        .child(&area)
        .hexpand(true)
        .vexpand(true)
        .build();
    let middle = gtk::Box::new(gtk::Orientation::Vertical, 4);
    middle.append(&bar);
    middle.append(&map_scroll);

    // Picking a speaker shows where they lie.
    let speakers = speakers::Speakers::new(game.clone(), {
        let (view, refresh) = (view.clone(), refresh.clone());
        let (list, map_scroll) = (list.clone(), map_scroll.clone());
        move |place| {
            list.select_row(list.row_at_index(place.level as i32).as_ref());
            let v = View {
                square: Some((place.x, place.y)),
                ..view.get()
            };
            view.set(v);
            refresh();
            for (adjustment, at) in [
                (map_scroll.hadjustment(), place.x),
                (map_scroll.vadjustment(), place.y),
            ] {
                let middle = (at as i32 * v.cell + v.cell / 2) as f64;
                adjustment.set_value(middle - adjustment.page_size() / 2.0);
            }
        }
    });

    let tabs = gtk::Notebook::new();
    tabs.append_page(&square_scroll, Some(&gtk::Label::new(Some(ui::TAB_SQUARE))));
    let speakers_page = tabs.append_page(
        &speakers.widget,
        Some(&gtk::Label::new(Some(ui::TAB_SPEAKERS))),
    );
    tabs.append_page(&level_scroll, Some(&gtk::Label::new(Some(ui::TAB_LEVEL))));
    tabs.append_page(&game_scroll, Some(&gtk::Label::new(Some(ui::TAB_GAME))));

    tabs.append_page(
        &pictures::gallery(game.clone()),
        Some(&gtk::Label::new(Some(ui::TAB_PICTURES))),
    );

    let click = gtk::GestureClick::new();
    click.connect_pressed({
        let (game, view, refresh) = (game.clone(), view.clone(), refresh.clone());
        let tabs = tabs.clone();
        move |_, _, px, py| {
            let mut v = view.get();
            let (x, y) = (px as usize / v.cell as usize, py as usize / v.cell as usize);
            if x >= SIZE || y >= SIZE {
                return;
            }
            v.square = Some((x, y));
            view.set(v);
            refresh();
            let body = game.maps[v.level]
                .bodies
                .iter()
                .find(|b| (b.x, b.y) == (x, y));
            match body {
                Some(body) => {
                    speakers.select(body.code);
                    tabs.set_current_page(Some(speakers_page));
                }
                // Leave the other tabs be, but this one would now be stale.
                None if tabs.current_page() == Some(speakers_page) => {
                    tabs.set_current_page(Some(0));
                }
                None => {}
            }
        }
    });
    area.add_controller(click);

    let side = gtk::ScrolledWindow::builder()
        .child(&list)
        .width_request(230)
        .hscrollbar_policy(gtk::PolicyType::Never)
        .build();
    let root = gtk::Box::new(gtk::Orientation::Horizontal, 4);
    root.append(&side);
    root.append(&middle);
    root.append(&tabs);
    window.set_child(Some(&root));
    list.select_row(list.row_at_index(0).as_ref());
}

fn draw(
    cr: &cairo::Context,
    game: &Game,
    images: &pictures::Images,
    v: View,
) -> Result<(), cairo::Error> {
    let c = v.cell as f64;
    images.level(cr, game, v.level, c * SIZE as f64)?;
    let pictured = v.cell >= map::PICTURES_FROM;
    for mark in map::marks(game, v.level) {
        let shown = match mark.layer {
            Layer::Items => v.items,
            Layer::Monsters => v.monsters,
        };
        if !shown {
            continue;
        }
        if pictured && mark.art.is_some() {
            images.mark(cr, &mark, c)?;
        } else {
            let (dot, (r, g, b)) = (&mark.dot, mark.dot.colour);
            cr.set_source_rgb(r, g, b);
            cr.arc(dot.x * c, dot.y * c, dot.r * c, 0.0, TAU);
            cr.fill()?;
        }
    }
    if let Some((x, y)) = v.square {
        cr.set_source_rgb(1.0, 0.35, 0.0);
        cr.set_line_width(3.0);
        cr.rectangle(x as f64 * c, y as f64 * c, c - 1.0, c - 1.0);
        cr.stroke()?;
    }
    Ok(())
}
