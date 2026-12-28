# Community server list

`servers.json` is fetched by the game when a player opens the server list. To add your server, open a pull request that adds an entry:

```json
{ "name": "My server", "host": "play.example.com", "port": 8910, "description": "Friendly, PvE, 8 slots." }
```

- `host`: a public address (name or IP). `port` is the game UDP port, 8910 by default.
- The game asks each server for its live name, map, players and ping, so keep the entry short.
- Only list a server you run, that is online, and that follows the project's rules (no malware, no hate content). Entries may be removed if the server stays offline.
