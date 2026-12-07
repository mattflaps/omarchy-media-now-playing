# Media Now Playing

One Omarchy bar icon for your **Plex**, **Silo** and **Jellyfin** media servers: who is streaming
what, and whether each server is up.

![Media Now Playing panel](preview.png)

- **Bar icon**: the logo of the server that is streaming, or a play icon when nothing is playing
  or several servers are. The number is the total stream count. Dimmed when idle or when a server
  has a problem.
- **Left click**: a panel with a section per server: its status (stream count, "nothing playing",
  can't reach, key rejected…) and each stream: title, episode, user/profile, device,
  direct/remux/transcode, remote, progress.
- **Right click**: refresh. **Middle click** (or Enter / `o` in the panel): open the streaming
  server's web app. Clicking a server header or a stream opens that server.

Each server is only checked when you give it a URL, so use any one, two or all three.

## Install

```
omarchy plugin add https://github.com/mattflaps/omarchy-media-now-playing.git --enable
```

Then set up at least one server (below). Until you do, the panel says "No servers set up".

## Requirements

- Omarchy 4.5 or newer (shell plugins).
- `bash` and `curl`. The widget runs `sessions.sh`, which calls each server's API with curl.
- A media server you can reach from this machine, and a key for it:

| Server | Key | Default key file |
|---|---|---|
| Plex | Your X-Plex-Token (Plex support article "Finding an authentication token / X-Plex-Token") | `~/.config/omarchy/plex-token` |
| Silo | An **admin** API key (`sa_…`, Admin → API keys). Live sessions are an admin endpoint. | `~/.config/omarchy/silo-token` |
| Jellyfin | An API key (Dashboard → API Keys) | `~/.config/omarchy/jellyfin-token` |

## Configure

1. Put each key on the first line of its file, readable only by you:

   ```
   printf '%s' 'YOUR-KEY' > ~/.config/omarchy/silo-token
   chmod 600 ~/.config/omarchy/silo-token
   ```

2. Add the server URLs to the widget's entry in `~/.config/omarchy/shell.json`:

   ```json
   {
     "id": "io.github.mattflaps.media-now-playing",
     "plexUrl": "http://192.168.1.10:32400",
     "siloUrl": "http://192.168.1.10:8070",
     "siloWebUrl": "https://silo.example.com",
     "jellyfinUrl": ""
   }
   ```

| Setting | Default | Meaning |
|---|---|---|
| `plexUrl` / `siloUrl` / `jellyfinUrl` | empty (off) | Base URL the widget calls for that server |
| `plexWebUrl` / `siloWebUrl` / `jellyfinWebUrl` | app.plex.tv / server URL / server URL + `/web/` | Page opened for that server |
| `plexTokenFile` / `siloTokenFile` / `jellyfinTokenFile` | see the table above | Key files |
| `refreshIntervalSec` | `30` | How often each server is checked (every 5 s while the panel is open) |
| `hideWhenIdle` | `false` | Hide the icon when nothing is playing (it still shows on errors) |

## Remove

```
omarchy plugin remove io.github.mattflaps.media-now-playing
```

Then delete any key files you made, e.g. `rm ~/.config/omarchy/{plex,silo,jellyfin}-token`.

## What it does (and doesn't)

- Only reads: Plex `GET /status/sessions`, Silo `GET /api/v2/admin/sessions`,
  Jellyfin `GET /Sessions`. It never pauses, stops or changes anything on your servers.
- Talks only to the server URLs you configure. Nothing else leaves your machine.
- Passes keys to curl through a file descriptor, so they don't show up in the process list.
- Runs no background services, needs no root, starts no extra Quickshell processes, and doesn't
  touch your configuration.

## Tests

```
node tests/model.test.js
```

## License

MIT, see [LICENSE](LICENSE). Plex, Silo and Jellyfin are trademarks of their owners; this plugin is
not affiliated with them. The Silo and Jellyfin bar marks are simplified single-colour drawings
made for this plugin; the Plex icon comes from Nerd Fonts.
