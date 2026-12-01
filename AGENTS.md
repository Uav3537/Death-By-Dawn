# Project Rules

## Networking
- Client/server messaging goes through `@tilua-types/bridge` (`bridge.send` / `onServer` / `sendTo` / `sendAll`). Never make RemoteEvents or RemoteFunctions by hand.
- Same-side communication that would use BindableEvents becomes plain module imports (exported functions/signals; tilua supports circular imports). Do not use Bindables.
- Remote instances that only mark capabilities (e.g. `Abilities.<Name>`) become `BoolValue` markers.
