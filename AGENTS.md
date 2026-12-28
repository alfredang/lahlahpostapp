# LahLah Post, iOS

SwiftUI, Swift 6, iOS 18+, universal. Bundle id `com.tertiaryinfotech.lahlahpost`, team `GU9WTSTX9M`.
Android twin: `~/projects/tertiary/mobile/Android/lahlahpostapp` (`sg.com.tertiarycourses.lahlahpost`).
Backend: `~/projects/tertiary/lahlahpost`, live at `https://lahlahpost.tertiaryinfotech.com`.

- `project.yml` is the source; `LahLahPost.xcodeproj` is generated. Run `xcodegen generate` after adding a file.
- `Mode` (Models.swift) has the two kinds of post and their channels. Social marketing uses `/api/internal/social-copy` and `/api/internal/image`, so the website must be deployed first.
- `ThemeChoice` (Theme.swift): light by default. The launch screen is always light because iOS can't read the setting that early.
- `HeroStage` (sign-in hero) draws every frame from the time alone, so it can pause and holds still for Reduce Motion. Pick the sign-in layout by width, never height: the keyboard changes the height, and switching layout then closes it.
- `Core/PostDraft.swift` holds every rule for sending a post and the form fields the server expects. Android's `PostDraft.kt` mirrors it, tests included: change both.
- Sign-in is the website's `sp_session` cookie, kept in the Keychain. A 401 returns the user to sign-in.
- There is no Google sign-in in the app, so Apple's rule 4.8 (offer an equal login) doesn't apply.
- The app never mentions plans, prices or upgrading. `API.forPhone` strips that from server messages.
- The TikTok section follows TikTok's posting rules: nothing chosen for the user, disclosure, linked terms. Don't add defaults.
- `DemoServer` is debug only and backs the UI tests and store screenshots.
