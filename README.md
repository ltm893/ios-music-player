# ios-music-player

> [!IMPORTANT]
> This app is built on [aws-cdk-cognito-s3-base](https://github.com/ltm893/aws-cdk-cognito-s3-base). It shares the base stack's Cognito user pool and S3 storage. Deploy the base stack first.

iOS music player for MP3s in your app Documents folder, with optional **cloud download** from a private S3-backed API (Cognito auth + presigned URLs). This repo is the client only. It expects outputs from a deployed [aws-cdk-dropbox](https://github.com/ltm893/aws-cdk-dropbox) stack (API Gateway + Cognito + bucket). The family map is in [aws-cdk-cognito-s3-base](https://github.com/ltm893/aws-cdk-cognito-s3-base#repo-family).

## Requirements

- Xcode (project targets recent iOS SDKs)
- A `dliv_outputs.json` (same schema as your stack’s `dropbox_outputs.json`) — **not** committed; see setup below

## Setup

1. Clone the repo and copy the example config. Fill in values from your deployment:

   ```bash
   git clone https://github.com/ltm893/ios-music-player.git
   cd ios-music-player
   cp dliv_outputs.example.json dliv_outputs.json
   cp dliv_outputs.example.json ios/MusicPlayer/MusicPlayer/dliv_outputs.json
   ```

2. Edit both copies with your `aws_region`, Cognito pool + app client ids, API `base_url`, and `private_bucket` name.

3. Open **`ios/MusicPlayer/MusicPlayer.xcodeproj`** in Xcode.

4. Ensure **`dliv_outputs.json`** inside `MusicPlayer/MusicPlayer/` is included in the app target’s **Copy Bundle Resources** (so `CloudService` can load it at runtime).

## Build & run

Select the **MusicPlayer** scheme, pick a simulator or device, then **Run** (⌘R).

Background playback uses **`Application-Info.plist`** merged with the generated Info plist (`UIBackgroundModes` → `audio`).

## Repo layout

| Path | Purpose |
|------|---------|
| `ios/MusicPlayer/` | Xcode project + Swift sources |
| `dliv_outputs.example.json` | Example API/Cognito config |
| `CONTEXT.md` | Maintainer notes and architecture |
| `LICENSE` | BSD-style terms + attribution |

## License

See **[LICENSE](./LICENSE)**. Use of this code requires **reasonable attribution** to the copyright holder, in addition to the usual redistribution notice requirements.
