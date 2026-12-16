# Vimel's mpv portable_config

Following scripts are completely independent.

## touch.lua

* Function: Touch control support for mpv via RDP.
    - Tap gestures: Left 20% → sub-seek -1 or seek -5; Center 60% → play/pause; Right 20% → sub-seek +1 or seek +5.
    - Swipe gestures: Horizontal drag → seek (proportional to duration); Vertical drag left half → playback speed; Vertical drag right half → volume.

## dump-info.lua

* Function: Dump file info (same as pressing I) to a text file next to the video.
* Hotkey: Ctrl + I

## dualsubs-init.lua

* Function: Automatically load dual subtitles on startup.
* dualsubs-init.conf: Primary and secondary subtitle language preferences.

## dualsubs-swap.lua

* Function: Quickly swap positions of primary and secondary subtitles.
* Hotkey: Alt + u

## dualsubs-reload.lua

* Automatically reload external subtitle when updated without changing the current subtitle display track.

## dualsubs-creat.lua

* Function:
    - Create bilingual ASS subtitles with pop movie style
    - Uses currently selected primary and secondary subtitles
    - Supports both external and embedded subtitles
* Hotkey: Shift + b

## sub-pos-toggle.lua

* Function: Toggle primary and secondary subtitle positions between bottom and top.
* Hotkey: Alt + t
* Related: Alt + r / Alt + R to adjust secondary subtitle position up/down.

## cycle-profiles.lua

* Function: Cycle through window size/position profiles (autofit-max, autofit-large, autofit-normal, autofit-small, left-2/3, right-2/3).
* Source: https://github.com/VimWei/mpv-config

## context_menu.lua

* Function: Default context menu of mpv (bundled since mpv 0.4.1).

## chapters.lua

* Function:
    - Add/edit/remove chapters in mpv, load a sidecar file on startup, and save edits back to it.
    - Sidecar content is FFmpeg metadata (FFmetadata), written in nanoseconds without `TIMEBASE`.
* Sidecar lookup order (same directory as the video):
    1. `<video filename>.ffmeta` (e.g. `lesson.mp4.ffmeta`)
    2. `<video stem>.ffmeta` (e.g. `lesson.ffmeta`)
    3. `<video filename>.ffmetadata` (legacy)
* Saving:
    - Edits are saved back to the sidecar that was loaded.
    - With no existing sidecar, the default is `<video stem>.ffmeta` (e.g. `lesson.ffmeta`).
    - `script-opts/chapters.conf`: `autosave=yes` by default.
    - `autoexportFormats` can additionally export `list.txt`, `txt`, `xml` next to the video
      (`<video filename>.chapters.<format>`); these exports are not reloadable by mpv.
    - Manual save writes even without edits; removing all chapters can be saved.
* Hotkey:
    - Ctrl+n       script-binding   chapters/add_chapter
    - Alt+n        script-binding   chapters/edit_chapter
    - Ctrl+.       script-binding   chapters/write_chapters
    - Ctrl+Alt+,   script-binding   chapters/remove_chapter
    - Ctrl+Alt+.   script-binding   chapters/bake_chapters
    - Additional bindings (bind in `input.conf` if needed): `write_xml`, `write_txt`,
      `write_list`, `write_ffmetadata`, `mkvpropedit`, `validate_for_youtube`
* Synced upstream updates: hook priority 10 (recent mpv compatibility), `manual_save`
  semantics, bake/stream-copy fixes, mp4 0:00 chapter, `mkvpropedit`, YouTube validation,
  and export formats. Local-only changes kept: nanosecond FFmetadata timebase and
  `.ffmeta` sidecar naming.
* Ref:
    - Based on https://github.com/mar04/chapters_for_mpv

## @python/mpvchapter/mpvchapter.py

* Status: legacy; migrated to DachuFlow plugin `video/auto_chapter` (kept for reference).
* Function:
    - Automatically create video chapters by detecting silent audio segments.
    - Uses FFmpeg for audio processing.
* Features:
    - Smart thresholding: Auto-adjusts silence detection to fit the video's audio characteristics.
    - Highly Customizable: A `config.json` file allows for detailed adjustments.
    - Batch Processing: Capable of handling multiple video files in one go.
* Usage:
    - Run the script via `python python/mpvchapter/mpvchapter.py`.
* Ref:
    - The script's own README at `python/mpvchapter/README.md` provides more details.

## @python/video_reencoder/video_reencoder.py

* Function: Batch re-encode video files using FFmpeg.

## Archive Script

Legacy scripts kept for reference (some were shared in forum links). They are not loaded by mpv; newer implementations live in DachuFlow plugins.

### chapter-converter.lua

* Function: converted chapter format between YouTube (`.chapter`) and mpv FFmetadata (`.ffmetadata`).
* Hotkey: previously `Ctrl+y` (`youtube-to-mpv`) / `Ctrl+Alt+y` (`mpv-to-youtube`); bindings removed from `input.conf`.
* Status: migrated to DachuFlow plugin `video/chapter_converter` (now writes `.ffmeta`, still reads legacy `.ffmetadata`).
* File: `archive/chapter-converter.lua`

### srt-resegment.lua

* Function:
    - Resegment srt by synchronize plain text with whisper's word-level timestamps JSON
* Hotkey:
    - input.conf: Ctrl+r script-binding srt_resegment (removed; archived)
* Status: migrated to DachuFlow plugin `subtitle/srt_resegment` (archived here for reference; `script-opts/srt-resegment.conf` moved to `archive/srt-resegment.conf`)
* ref:
    - https://github.com/VimWei/WhisperTranscriber
    - https://github.com/VimWei/WhisperXTranscriber

### srt-to-word-level-json.lua
* Function:
    - Convert YouTube auto-generated SRT to JSON with word-level timestamps.
    - Calculate word-level timestamps using character length as a basis.
* Hotkey:
    - input.conf: Ctrl+e script-binding srt_to_word_level_json (removed; archived)
* Status: migrated to DachuFlow plugin `subtitle/srt_to_word_timestamps` (archived here for reference)
* ref:
    - srt-resegment.lua: resegment srt by synchronize plain text with JSON
