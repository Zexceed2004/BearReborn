# BearReborn

Theos tweak for Tumblr **34.4** (iOS 15+, rootless). Build via the GitHub Actions
workflow (`.github/workflows/build.yml`) and download the `.deb` from the run's artifacts.

Features (hook points verified against the decrypted 34.4 binary):
- Hide ads / sponsored posts (`TMTimelineObjectFeedVisibilityDeterminer`)
- Confirm before liking (`PostCellResponder`, `PostControlResponder`)
- Long-press a video to save it to Photos (`TMVideoPlayer.VideoPlaybackView`)
- Stop videos auto-replaying (`TMVideoPlayer.VideoPlayer playerDidPlayToEnd:`)
- Status-bar tap undo for scroll-to-top

Class names are specific to Tumblr 34.4; other versions may need updates.
