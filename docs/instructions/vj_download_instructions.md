# VJ YouTube downloads

Clips for Fosfora VJ backgrounds (projector at 1080p; Fosfora scales sources up).

## Queue

| File                                  | Purpose                                                                                                   |
| ------------------------------------- | --------------------------------------------------------------------------------------------------------- |
| `docs/1_youtube_links_to_download.md` | URLs still to fetch (per-line notes for clip timing). Prefix a URL with `#` on the whole line to skip it. |
| `docs/2_youtube_links_done.md`        | Finished items with YouTube title, URL, Elephant path, size, duration                                     |

**Output:** `/Users/dysell/Library/Mobile Documents/com~apple~CloudDocs/VJ/YouTube/<group>/`  
`<group>` is the `# Heading` in the queue (e.g. `Abstract fluids`).

**Filenames:** ASCII-only, underscores, no emoji or `｜` / `⧸` —  
`Short_Title_VIDEO_ID_1280x720_vj.mp4` (e.g. `Cozy_Fireplace_4K_HDR_60fps_qeWLeTQAjzU_1280x720_vj.mp4`).  
Re-name existing library: `docs/scripts/vj-rename-youtube-library.sh`.

When a download finishes, remove its URL from `1_…` and record it in `2_…` under the same group (use `# Misc` if needed).

## Batch script (preferred)

From the **repo root**:

| Command                              | Action                                                                 |
| ------------------------------------ | ---------------------------------------------------------------------- |
| `make youtube-vj`                    | Run batch download (video only, no audio)                              |
| `make youtube-vj-audio`              | Same queue; download **video + audio**, encode to AAC in MP4           |
| `make youtube-vj-status`             | Running? progress %, current item, log tail                            |
| `make youtube-vj-audio-status`       | Status for the audio batch                                             |
| `make youtube-vj-stop`               | Stop immediately                                                       |
| `make youtube-vj-audio-stop`         | Stop audio batch immediately                                           |
| `make youtube-vj-stop-next`          | Finish current item, then stop                                         |
| `make youtube-vj-audio-stop-next`    | Finish current item, then stop audio batch                             |
| `make youtube-vj-restart-next`       | Stop after current item, wait, then start again (use after `git pull`) |
| `make youtube-vj-audio-restart-next` | Same for the audio batch                                               |

```sh
make youtube-vj
```

Scripts live in `docs/scripts/`. State: `~/.cache/yt-dlp/youtube-vj.{pid,state}` (audio job: `youtube-vj-audio.{pid,state}`).

- Batch downloads use explicit yt-dlp flags in `vj-download-all.sh` (not your global `~/.config/yt-dlp/config`, so silent and audio jobs do not interfere). Post-encode: `~/.config/yt-dlp/vj-720.sh` or `vj-720-audio.sh`
- Short section clips first, then shorter full videos, then long sources
- Skips files already present (by YouTube id in the filename)
- Updates the two queue docs after each success
- Log: `~/.cache/yt-dlp/vj-batch.log` (audio: `vj-batch-audio.log`)

Safe to re-run if the Mac sleeps or the job stops.

## Default format (download + encode)

| Setting    | Value                                                                                       |
| ---------- | ------------------------------------------------------------------------------------------- |
| Resolution | **1280×720**, 16:9 (letterbox pad, no stretch)                                              |
| Codec      | **H.264** MP4; **no audio** (`make youtube-vj`) or **AAC stereo** (`make youtube-vj-audio`) |
| Frame rate | **≤24 fps** (15 fps sources stay 15; 30/60 → 24)                                            |
| Length     | **Full video** unless the queue asks for a section (trim to 6–10 s loops in Fosfora later)  |

yt-dlp: video only, max 720p (`~/.config/yt-dlp/config`). Encode runs automatically after each download lands on Elephant (`~/.config/yt-dlp/config`). Long sources take a long time to encode on the iMac.

**Why 720p:** ~2.25× less memory than 1080p for little visible gain on this projector. Target loops: **6–10 s at 15–24 fps** (~0.3–0.8 GB unpacked per loop; two loops on screen is the design budget). Hard limits in app: ~24 s @ 24 fps / ~39 s @ 15 fps at 720p—still prefer 6–10 s.

## Section clips (only when noted in the queue)

Pass range on the **command**, not in global config:

```sh
yt-dlp --download-sections "*0:20-0:30" --force-keyframes-at-cuts \
  -P "/Users/dysell/Library/Mobile Documents/com~apple~CloudDocs/VJ/YouTube/Fireplace" \
  "https://youtu.be/qeWLeTQAjzU"
```

`*` = section syntax. `--force-keyframes-at-cuts` avoids starting early on keyframe-only cuts.

| Queue note                                         | Range              |
| -------------------------------------------------- | ------------------ |
| Calm river, first fireplace, campfire by the river | `*0:20-0:30`       |
| Campfire in the snow                               | `*1:00:00-1:00:10` |
| Winter cabins, stormy ocean (no start time)        | `*0:00-0:10`       |

`youtube.com/live/…` sections work only when YouTube serves a **finished** recording, not a live stream.

Local files (not YouTube): see [convert_to_vj_format_instructions.md](./convert_to_vj_format_instructions.md) and `docs/scripts/convert-vj`.

## One-off download

Same as config defaults; set `-P` to the group folder:

```sh
yt-dlp -P "/Users/dysell/Library/Mobile Documents/com~apple~CloudDocs/VJ/YouTube/Aurora" \
  "https://youtu.be/miqbNFmbN2Q"
```
