# Code layout

Where the code is: the folders, the main scene tree and the settings that must not change. It changes
in the same commit as the code. The design, what the parts are and why, is on the wiki page
[Architecture](https://github.com/dubiouspotions/compufun/wiki/Architecture) (local copy:
`wiki/Architecture.md`).

## Folders

```
Godot/               the Godot project: everything the game loads
  main.tscn          the game: the world viewport, the UI layer, the F9 layer (run/main_scene)
  export_presets.cfg Web, Windows Desktop, MacOS, Linux; CI exports them by name. iOS and iOS Release (docs/ios.md) export an Xcode project
  default_bus_layout.tres  the audio buses: Master; Shop, everything heard from the shop (it pans right while the player is in the storage room), fed by Voice for the customers' voices, Win95, Street (muffled until the door opens) and Room (the shop's reverb); Storage, the storage room's reverb
  game.gd            the Game autoload
  shaders/           psx_world.gdshader (its body in psx_world.gdshaderinc; psx_world_layered.gdshader draws it in the transparent pass, in sorting_offset order), psx_post.gdshader, psx_post_world.tres (the world's post material); pulse_ring.gdshader (the beating ring around a panel screw that can turn), case_ghost.gdshader (the ghost of an empty place in an open case, seen through its pieces but not its walls)
  shaders/crt_looks/ the CRT looks: the Screen View's (crt.gdshader) and the 3D bench screen's (crt_world.gdshader)
  props/             one scene per placeholder model: crt_monitor, pc_tower, counter, shelf, part_box, ...
  props/parts/       the model of each part: motherboard, cpu, fan, ram, gpu, hard_drive
  props/case_fronts/ the fronts of the computer cases (Computer.case_front): drive bays, floppy drives, badges
  parts/             part.gd and piece.gd, and one Part per part or place: <id>.tres (ram_1 and ram_2 are the RAM slots)
  materials/         one shared material per surface; textures/ holds the PNGs
  rooms/             hotspot.tscn, view_marker.gd, ground.gd (a floor and its footsteps) and clickable_outline.tres (how a thing that takes a click now pulses, its hover outline, and the red hover outline of a broken piece), shared by all rooms
  rooms/shop/        shop.tscn, storage.tscn (the storage room), outside.tscn (the back alley, the sky, day and night, rain and its sound, the city ambience), job_slots.tscn (the work mat and its slots), job_computer.tscn (one job's computer), open_case.tscn (a computer lying on its side), bench.tscn (the bench screen, keyboard and VGA cable), work_cables.tscn (the cables from the work computer to its screen, the printer and the modem), pipedream.tscn (the Win95 Pipes that grow out of the trash can in front of the work desk, leaving the middle of each hotspot clear), ceiling_mouse.tscn (the easter egg in the ceiling), hand.tscn (the part in the hand, held in front of the camera), the_end.tscn (the body with the pipe through the chest, at the end), their meshes and textures, sound_zones.tscn (where a 3D sound plays: in the shop with the Room reverb, in the storage room with the Storage reverb, or on the Street bus)
  people/<name>/     person.tres, portrait_<mood>.png, face.png
  customers/         one .tres per customer, customer_body.tscn, photo_relief.gd (the upper body from the portrait), pixel_dissolve.tscn (a body falling apart into cubes, Game.dissolving), job.gd (one computer on the counter)
  customers/<name>/  the pictures and texts in that customer's files, such as pierre/castle_01.png, activist_guy/mirc_logs/ (his chat logs, docs/mirc.md) and <name>/documents/ (Office documents: .doc files hold RTF)
  voices/            one .wav per customer line, rendered by Chimera; voices.gd names and renders them
  voices/persons/    voice persons (VoicePerson), one per people/<name>/: who speaks, a body with its build and timbre; the bottom layer
  voices/moods/      the voice of each mood (VoiceMood): speed, pitch, pitch swing and more; the middle layer
  voices/effects/    voice effects (VoiceEffect): a base, an alternate and a curve; the top layer
  voices/live/       the live voice: live_voice.js (web), the dictionary; tools/build-voice.sh adds the wasm, the libraries and the .gdextension
  sounds/            sound effects: the audio files, and one SoundSet .tres per effect (its takes,
                     volume and pitch range), exported where the effect happens; hum.gd, a quiet loop
                     that plays while a thing runs (the storage bulb, a PC's fans, a CRT); hard_drive.gd, a
                     computer's drive seeking while it reads (CompuFunDB's search, Win95 loading)
  problems/          one .tres per problem: its mechanics (its text is in story/problems/)
  corruption/        one scene per corruption sign (<id>.tscn); corruption_sign.gd is their base, corruption_signs.gd loads them all into the shop
  story/             the story files (docs/dialogue.md): days/, errands/, problems/, callouts/, computers/ (the setup patches), bible/ and symptoms.keywords (CompuFunDB's search words); day.gd, errand.gd, call_outs.gd and setup_patch.gd, the Day, Errand, CallOuts and SetupPatch they load into; story_format.gd reads and writes them, story_files.gd loads the week with a writer's drafts over it, story_check.gd finds its missing links
  endings/           one Ending per way the week can end (ending.gd): finale.tres (the default), pipes.tres (off)
  finale/            the finale, the default ending (and from the F2 World tab): finale.tscn (the corruption, the bluescreen, the credits), credit.tscn (one person in the credits), host_boot.gd (the player's own computer, faked: its restart and its error), apple_logo.svg, finale_text.tres (all its text)
  ui/                loading screen, dialogue overlay, phone call (whom to call for a pickup), post-it label (the Workview post-it's text), carried printout (the printout that the player carries: low on the left, or raised on the right side of the view and beside the CompuFunDB screen), end of day (the close-the-shop question, in the game's panel or, at the last close of the week, a Win95 message box; the night between two days, "DAY N" drawn at 480 × 270 through psx_post like the world), window_bluescreen.tscn (the bluescreen over the window, in the finale), screen view, bench screen, CRT screen and tube, debug menu, F9 screen, theme.tres
  ui/touch/          the touch controls (docs/ios.md): TouchControls, the trackpad and keyboard for the Screen View and CompuFunDB, their movable panels, the debug strip; touch_input.gd tells a finger from a mouse, tap_gate.gd makes a finger click on lift
  ui/logos/          the CompuFun logos (the game icon, the loading screen, the boot splash, the sign in the shop)
  win95/             the Win95 interface (the Win95 developer's folder); clean_install.tres is a fresh Win95 install, which a new hard drive brings (Problem.new_part_setup)
  win95/office/      the Office 97 apps: office_window.tscn, the frame that Word and Excel share (title, menus, toolbars, status bar, the Office Assistant's layer), office_theme.tres (the flat toolbar buttons), icons/ (the toolbar buttons and the program icons); word.tscn (Word, with word_ruler.gd); excel.tscn (Excel), its grid (worksheet.gd) and its .xls cell format (xls_sheet.gd, docs/xls.md); powerpoint.tscn (PowerPoint), its slides (slide_view.gd), its dialogs (ppt_*_dialog.tscn), Slide Show (ppt_show.tscn), its .ppt text format (ppt_deck.gd, docs/ppt.md) and designs/ (one PptDesign per design template, backgrounds that tools/make_ppt_designs.py draws); office_properties.tscn (File > Properties); office97.tres (the install in C:\Program Files that every customer's setup lists in program_files) with its shortcuts, Word's and Excel's on every desktop (Win95Setup.copy); shortcut_bar.tscn (MSOFFICE.EXE, the Office Shortcut Bar). Word and WordPad edit a rich_document.gd on a rich_editor.gd page and keep .doc files as RTF (win95/rtf.gd); win95/spelling.gd is Word's word list; assistant/ (the Office Assistant: assistant.tscn in every Office app, his balloon, his Options dialog, his poses and bulb that tools/crop_clippy.sh cuts from Office 97, tips.txt that writers edit)
  win95/applets/     the Control Panel's applets: applet.gd, one Applet .tres per icon, and each one's property sheet
  win95/savers/      the screensavers: saver.gd, their base, and one Saver each; SAVERS in applets/display_screensaver.gd names them
  win95/theme/schemes/  Win95's 27 colour schemes, one Win95Palette each, read from the VM's registry
  win95/theme/icons_extracted/  every icon in a Windows 95 install, named, with manifest.json (docs/win95-icons.md)
  win95/midi/        recordings that .mid files play in Media Player (Godot plays no MIDI)
  win95/solitaire/   Solitaire: the rules (klondike.gd), the window, the table and the card pictures
  win95/netscape/    Netscape Navigator's pictures (web_browser.tscn is the browser): the logo, the toolbar icons, the splash
  win95/mirc/        mIRC's pictures (mirc.tscn is the IRC client, docs/mirc.md): the icons and the toolbar buttons
  compufun_db/       CompuFunDB, the DOS database on the work computer, its VGA font, the work computer's boot (a 386), its drive (work_drive.tres) and the DOS prompt that Ctrl+C drops to (dos_screen.gd, which runs win95/dos_shell.gd, the MS-DOS Prompt's commands)
  compufun_db/tracker/  CompuTrack, the tracker that the DOS prompt runs (C:\TRACKER\CT.EXE): compu_track.tscn, tracker_module.gd (a module and the time of each row) and one reader per format (mod_reader.gd, xm_reader.gd)
  compufun_db/tracker/songs/  the songs: each module beside its OGG, which tools/render_modules.sh renders; the exports carry the modules (include_filter)
  dev/               the Dev menu, the Voice Lab, story.gd (prints the story check), story_week_page.gd (the wiki's "The Week") and perf_probe.gd (what a frame costs, docs/performance.md); only the team's iOS export carries it, not iOS Release (the App Store)
  dev/trailer/       the trailers, three cuts of a 1996 TV commercial for CompuFun: trailer.tscn (cheerful), trailer_win95.tscn (more Windows 95), trailer_bleak.tscn (deadpan); docs/trailers.md
  dev/story_lab/     the Story Lab (F4): story_lab.tscn, the week board, the problems (problem_panel.gd), the corruption signs and where the week starts them (sign_panel.gd; sign_starts.gd edits a start that the week board moves), the call-outs (call_outs_panel.gd), the drafts and the unfinished text (story_drafts.gd), the issue that Send makes, the text view's sidebar (text_sidebar.gd) with its reference of the format (how_to_write.txt), Play in editor, which plays a conversation in the game's dialogue box over the Lab (play_in_editor.gd)
  tests/             headless tests of the Game API: test.gd (the base), test_*.gd, run.gd (runs them all); songs/, CompuTrack's test songs from tools/make_test_songs.py
ios/                 the Xcode project for iOS, as the Godot export writes it: only its text is committed; ci_scripts/ci_post_clone.sh exports the rest on Xcode Cloud (docs/ios.md)
native/chimera_voice/  the live voice in Rust: wasm for the web, the ChimeraVoice extension for desktop
feedback/            the F9 reports (outside Godot, so Godot does not import them)
tools/               scripts; build-voice.sh builds the live voice; write-build-info.sh writes the version and commit that a build shows; run.sh plays the game without the editor; sync-wiki.sh clones or pulls the wiki into wiki/; make_castle_renders.py renders Pierre's castle pictures; make_crt_sounds.py synthesizes the bench screen's sounds; make_organs.gd builds the organs that replace the parts in Skater Bro's computer (problem organ_failure), the blood in its case and their wet materials; cut_organ_sounds.sh cuts the heartbeat, the wheeze and the squelches of the organs from Freesound recordings; make_case_stab.py synthesizes the stab as the organ computer's case opens; make_cd_sounds.py cuts the CD-ROM drive's button and tray sounds from recordings of a real drive; make_antivirus_label.sh draws the label of the CompuFun AntiVirus floppy; make_upgrade_floppy_label.sh draws the handwritten label of the young entrepreneur's boot floppy in the marker font in fonts/; make_floppy_disk.py draws the floppy disk's texture, its label with the Windows flag and its shutter; make_funtastic_sticker.sh draws the "Have a FUNtastic day" sticker on the counter; make_trash_poster.sh draws the "Is it broken? Throw it in the TRASH!" poster on the counter and its CambIon version with the Cambion symbol; make_privacy_poster.sh draws the notice in the storage room that customers' computers are private; make_pc_speaker.py synthesizes the PC speaker's tone; make_drip.py synthesizes the drops of the blood puddle landing on the floor; make_part_sounds.sh cuts the rattle and the clunks of misplaced parts; make_hdd_seek.sh cuts the work computer's hard drive seeks, which CompuFunDB's search plays; make_hang_buzz.sh cuts the buzz of a hung Win95; extract_win95_icons.py extracts the Win95 icons; make_busy_cursor.gd draws Win95's busy pointer; make_mouse_squeak.py synthesizes the ceiling mouse's squeak; make_end_sounds.sh makes the sounds of the end; make_trees.gd builds the tree meshes of the Outside; make_wall_shelf.gd draws and builds the shop's wall shelving of goods for sale, and the Windows 95 boxes of the sign win95_boxes; make_printer.gd draws and builds the dot-matrix printer under the work desk; make_phone.gd draws and builds the push-button desk phone on the counter and in the phone call; make_win_phone.gd draws and builds the Windows 95 Modems icon in 3D, the phone of the sign win_phone; make_flag_sticker.py draws the Korean flag sticker; make_activist_stickers.py draws the stickers on the activist's computer; make_mirc_art.py draws mIRC's icons and toolbar buttons; make_ppt_designs.py draws the backgrounds of PowerPoint's design templates; crop_clippy.sh cuts the Office Assistant's poses, his lightbulb and the balloon's bullet from screenshots of Office 97; make_clippy_silhouette.py draws the faceless paper clip that the sign clippy_jumpscare flashes in the storage doorway; make_asset_tag.py draws the asset tag on the office girl's computer; make_office_girl_art.py draws the office girl's Win95 wallpaper; make_dark_pinstripe.sh draws the retired accountant's; make_dark_wallpapers.sh draws the darker houndstooth, gold weave and clouds of the attractive guy, the top hat man and the skater bro; make_cambion_pictures.sh draws the day-7 Cambion pictures, the skater bro's wallpaper (the symbol on blood red) and the hat guy's photo (the symbol in pixels, white on black); make_note_arrow.py draws the arrow on the taped note; make_outdoor_steps.sh makes the asphalt and sidewalk footsteps; make_line_hiss.sh makes the hiss of the line under a phone call; make_compufun_jingle.sh makes the loading screen's jingle; make_trailer.sh records a cut of the trailer and gives it its tape and TV sound; chimera-moods.patch; make_portrait_backs.py asks an image model for each person seen from behind; render_modules.sh renders CompuTrack's songs to OGG with openmpt123; make_test_songs.py writes CompuTrack's test songs
wiki/                the GitHub wiki, cloned by tools/sync-wiki.sh (ignored by the repo)
docs/                the rules for people and agents: this code layout, code standard, build, gotchas, glossary
.github/workflows/   CI: tests and export on push, the live-voice release that the launchers download, releases (version tag, signing, itch.io deploy), the wiki's "The Week", Discord notifications
```

Play starts `ui/loading_screen.tscn`, which loads the main scene in the background:

```
Main (Node)                              the main buffer: the window
├─ World (SubViewportContainer, psx_post material, covers the canvas at 4 × in the design frame)
│  └─ SubViewport (480 × 270 at 16:9; grows with the canvas on mobile, docs/ios.md)  the world buffer
│     └─ the room (shop.tscn); its monitor shows the screen buffer
├─ UI (CanvasLayer)
│  ├─ the UI screens
│  ├─ ScreenView (screen_view.tscn: follows the bench screen, fades in for the Screen View)
│  │  ├─ ScreenBuffer (SubViewport, 640 × 480)  the screen buffer: updates while something draws it, embeds sub-windows
│  │  │  └─ BenchScreen (ui/bench_screen.tscn)
│  │  │     ├─ NoSignal (win95/no_signal.tscn), while the VGA cable hangs free
│  │  │     └─ win95/win95.tscn         the connected job's desktop; each job has one, the others run in a viewport that draws nothing, their Win95 sounds silent
│  │  ├─ Screen (crt_screen.gd)          shows the buffer at 2× through the CRT look, passes it the bent mouse; renders its glow in a viewport of its own
│  │  └─ Tube (crt_tube.gd)              this monitor's power, signal lock, degauss and sounds
│  └─ CompuFunDBView (screen_view.tscn again: follows the work monitor, fades in for CompuFunDB)
│     └─ ScreenBuffer (SubViewport, 640 × 480), Screen, Tube
│        └─ CompuFunDB (compufun_db/compufun_db.tscn)
├─ DebugMenu (CanvasLayer, F2)
├─ Feedback (CanvasLayer, on top of everything)
└─ TouchControls (CanvasLayer, ui/touch/touch_controls.tscn: shows while the last pointer input was a finger)
```

## Load-bearing settings

Do not change these without the team:

- **The Godot project is in `Godot/`, not the repo root.** Docs, CI and art sources stay out of Godot's import scan. CI's `working-directory` and artifact paths assume it.
- **GL Compatibility renderer.** The web export needs it. Forward+ breaks the web build.
- **`textures/vram_compression/import_etc2_astc=true`.** The macOS export is universal (arm64) and needs ETC2/ASTC textures. Without it, the macOS export fails.
- **`display/window/stretch/aspect` is `keep` with `aspect.mobile="expand"`.** Desktop and web show 16:9 with bars; mobile fills the screen, and the world buffer and the camera follow its shape (docs/ios.md, "Filling the screen").
- **`application/run/max_fps=60`.** V-Sync alone draws 120 frames a second or more on fast screens, which doubles the load (docs/performance.md).
- **The names of the export presets** (`Web`, `Windows Desktop`, `MacOS`, `Linux`). CI exports them by name.
