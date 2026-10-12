# Crick Routes shared mobile preview

React Native / Expo SDK 57, for iOS and Android. This migration is incomplete; the existing iOS application remains the supported client.

## Run

Use Node 24 and pnpm 11.25.0. From the repository root:

```sh
pnpm install --frozen-lockfile
pnpm typecheck
pnpm test
pnpm --filter @crick-routes/mobile start
```

Build/install a development client with `pnpm --filter @crick-routes/mobile ios` or `pnpm --filter @crick-routes/mobile android`. These need full Xcode or the Android SDK respectively. Expo development builds include the required native modules. Metro alone does not create an installed app.

The temporary native app identity is `app.crickroutes.migration` so this preview cannot overwrite the supported app's data. Change to release identity only after upgrade/import verification. Teams created here stay in this preview's SQLite database and are not synchronized.

`pnpm --filter @crick-routes/mobile exec expo export --platform all` checks JavaScript bundles for both platforms; it is not a native build or device test.

Available: five navigation destinations, locally persisted team creation/listing, a clearly labelled simulated fixture timeline, shared schema validation, video quality rules and pitch-zone classification. See `docs/migration/parity.md` for missing features. The fixture screen cannot analyze user videos.
