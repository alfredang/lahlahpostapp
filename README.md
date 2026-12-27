# LahLah Post for iPhone and iPad

Two kinds of post, sent with your own accounts:

- **Video marketing:** choose a video, write the words once or let AI write them for each channel, and post it to YouTube, TikTok and Instagram Reels.
- **Social marketing:** say what the post is about and AI writes one for Facebook, LinkedIn and Instagram, with an AI image, your own photo or no image.

The app is a client of the [LahLah Post](https://socialmediapost.tertiaryinfotech.com) website: accounts, channels, scheduled posts and history are the same in both.

## Run it

```bash
xcodegen generate
open LahLahPost.xcodeproj
```

Needs Xcode 26, XcodeGen and iOS 18 or later.

Debug builds accept these environment variables:

| Variable | Use |
|---|---|
| `LAHLAH_SERVER` | Another server, such as `http://localhost:3000` |
| `LAHLAH_DEMO=1` | Answers from memory, with no server or account |
| `LAHLAH_RESET=1` | Starts signed out |
| `LAHLAH_VIDEO` | Path of a video to load on launch |

## Test it

```bash
xcodebuild -project LahLahPost.xcodeproj -scheme LahLahPost -destination 'id=<simulator id>' test
```

The UI tests run against the in-memory demo server and save screenshots in the result bundle.

## Privacy

Passwords for the social networks are typed on each network's own sign-in page, never in the app. The LahLah Post session is kept in the Keychain on this device. The account can be deleted in the app.
[Privacy](https://www.tertiaryinfotech.com/privacy) and [Terms](https://www.tertiaryinfotech.com/terms).
