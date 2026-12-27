import XCTest
@testable import LahLahPost

final class PostDraftTests: XCTestCase {
    private let creator = TikTokCreator(nickname: "A", username: nil, privacyOptions: ["PUBLIC_TO_EVERYONE", "SELF_ONLY"], commentDisabled: false, duetDisabled: false, stitchDisabled: false, maxSeconds: 60)
    private let media = StoredMedia(path: "k.mp4", name: "a.mp4", size: 5, mime: "video/mp4")

    private func json(_ s: String?) throws -> [String: Any] { try XCTUnwrap(JSONSerialization.jsonObject(with: Data(try XCTUnwrap(s).utf8)) as? [String: Any]) }

    func testProblemsComeInOrder() {
        var d = PostDraft()
        XCTAssertEqual(d.problem(videoSeconds: 5, creator: nil), "Choose at least one channel")
        d.networks = [.youtube, .instagram]
        XCTAssertEqual(d.problem(videoSeconds: 5, creator: nil), "Add a title for YouTube")
        d.title = "T"
        XCTAssertEqual(d.problem(videoSeconds: 5, creator: nil), "Write a caption for Instagram")
        d.caption = "Hi"
        XCTAssertNil(d.problem(videoSeconds: 5, creator: nil))
        XCTAssertEqual(d.problem(videoSeconds: 1000, creator: nil), "This video is too long for Instagram")
        d.title = String(repeating: "x", count: 101)
        XCTAssertEqual(d.problem(videoSeconds: 5, creator: nil), "The YouTube title is too long")
    }

    func testTikTokNeedsChoicesAndItsOwnLengthLimit() {
        var d = PostDraft()
        d.networks = [.tiktok]
        d.caption = "Hi"
        XCTAssertEqual(d.problem(videoSeconds: 5, creator: nil), "Waiting for your TikTok account details")
        XCTAssertEqual(d.problem(videoSeconds: 5, creator: creator), "Choose who can watch on TikTok")
        d.tiktok.privacy = "SELF_ONLY"
        XCTAssertNil(d.problem(videoSeconds: 5, creator: creator))
        XCTAssertEqual(d.problem(videoSeconds: 61, creator: creator), "This video is too long for TikTok")
        d.tiktok.discloses = true
        XCTAssertEqual(d.problem(videoSeconds: 5, creator: creator), "Say what the TikTok video promotes")
        d.tiktok.setBranded(true)
        XCTAssertNil(d.tiktok.privacy, "paid partnerships can't be Only me")
    }

    func testPastScheduleIsRefused() {
        var d = PostDraft()
        d.networks = [.instagram]; d.caption = "Hi"; d.timing = .schedule; d.date = Date().addingTimeInterval(-1)
        XCTAssertEqual(d.problem(videoSeconds: 5, creator: nil), "Pick a time in the future")
    }

    func testOneCaptionIsNotRepeatedUnderATitle() throws {
        var d = PostDraft()
        d.networks = [.youtube, .instagram]; d.title = "Title"; d.caption = "Cap #tag"
        let f = try d.fields(profileId: "p", media: media)
        XCTAssertEqual(f["title"], "Title")
        XCTAssertEqual(f["description"], "Cap #tag")
        XCTAssertEqual(try json(f["overrides"]) as? [String: String], ["instagram_title": ""])
        XCTAssertNil(f["scheduledAt"])
        XCTAssertNil(try json(f["options"])["tiktok"])
    }

    func testOwnCaptionsAndSchedule() throws {
        var d = PostDraft()
        d.networks = [.youtube, .tiktok]
        d.ownCaptions = [.youtube: "First line\nMore", .tiktok: "Tok"]
        d.tiktok.privacy = "PUBLIC_TO_EVERYONE"; d.tiktok.ownBrand = true // ticked, then disclosure turned off
        d.timing = .schedule; d.date = Date(timeIntervalSince1970: 1_800_000_000)
        let f = try d.fields(profileId: "p", media: media)
        XCTAssertEqual(f["title"], "First line")
        XCTAssertEqual(try json(f["overrides"]) as? [String: String], ["tiktok_title": "", "tiktok_description": "Tok", "youtube_description": "First line\nMore"])
        let tk = try XCTUnwrap(try json(f["options"])["tiktok"] as? [String: Any])
        XCTAssertEqual(tk["privacy"] as? String, "PUBLIC_TO_EVERYONE")
        XCTAssertEqual(tk["brandOrganic"] as? Bool, false)
        XCTAssertEqual(f["scheduledAt"], "2027-01-15T08:00:00Z")
    }

    func testUntouchedDraftSharesOneCaption() {
        var d = PostDraft()
        d.networks = [.youtube]; d.ownCaptions = [.tiktok: "x"]
        XCTAssertFalse(d.isSplit, "a caption for an unselected channel doesn't split the form")
    }
}

final class SocialDraftTests: XCTestCase {
    private let media = StoredMedia(path: "k.jpg", name: "a.jpg", size: 5, mime: "image/jpeg")

    func testProblemsComeInOrder() {
        let picture = Picture.done(media, UIImage(), cropped: false)
        var d = SocialDraft()
        XCTAssertEqual(d.problem(image: .none, picture: .none), "Choose at least one channel")
        d.networks = [.instagram, .facebook]
        XCTAssertEqual(d.problem(image: .none, picture: .none), "Write your posts first")
        d.posts = [.facebook: "Hi", .instagram: " "]
        XCTAssertEqual(d.problem(image: .none, picture: .none), "Write a post for Instagram")
        d.posts[.instagram] = String(repeating: "x", count: 2201)
        XCTAssertEqual(d.problem(image: .none, picture: .none), "Shorten the post for Instagram")
        d.posts[.instagram] = "Hi"
        XCTAssertEqual(d.problem(image: .none, picture: .none), "Instagram needs an image. Add one, or turn Instagram off")
        XCTAssertEqual(d.problem(image: .ai, picture: .working), "Making your image")
        XCTAssertEqual(d.problem(image: .ai, picture: .failed("No")), "Make the image, or choose None")
        XCTAssertEqual(d.problem(image: .own, picture: .none), "Add your image, or choose None")
        XCTAssertNil(d.problem(image: .ai, picture: picture))
        d.timing = .schedule; d.date = Date().addingTimeInterval(-1)
        XCTAssertEqual(d.problem(image: .ai, picture: picture), "Pick a time in the future")
        d.timing = .now; d.networks = [.facebook]
        XCTAssertNil(d.problem(image: .none, picture: .none), "only Instagram needs an image")
    }

    func testFields() throws {
        var d = SocialDraft()
        d.networks = [.instagram, .facebook]
        d.posts = [.facebook: "\nFace one\nTwo ", .instagram: "Gram", .linkedin: "Off"]
        let f = try d.fields(profileId: "p", media: media)
        XCTAssertEqual(f["type"], "photos")
        XCTAssertEqual(f["title"], "Face one")
        XCTAssertEqual(f["description"], "Face one\nTwo")
        XCTAssertEqual(f["platforms"], #"["facebook","instagram"]"#)
        XCTAssertEqual(f["overrides"], #"{"facebook_description":"Face one\nTwo","facebook_title":"","instagram_description":"Gram","instagram_title":""}"#)
        let words = try d.fields(profileId: "p", media: nil)
        XCTAssertEqual(words["type"], "text")
        XCTAssertEqual(words["stagedMedia"], "[]")
    }

    func testPhotosAreCroppedToWhatInstagramTakes() {
        func fit(_ w: Int, _ h: Int) -> [Int] { let f = PhotoFit(w, h); return [f.x, f.y, f.width, f.height, f.outWidth, f.outHeight, f.cropped ? 1 : 0] }
        XCTAssertEqual(fit(1000, 1000), [0, 0, 1000, 1000, 1000, 1000, 0])
        XCTAssertEqual(fit(1200, 2000), [0, 250, 1200, 1500, 1200, 1500, 1])
        XCTAssertEqual(fit(3000, 1000), [545, 0, 1910, 1000, 1440, 754, 1])
        XCTAssertEqual(fit(4000, 3000), [0, 0, 4000, 3000, 1440, 1080, 0])
    }

    func testAPhotoTakenSidewaysIsTurnedAndCropped() async throws {
        let format = UIGraphicsImageRendererFormat(); format.scale = 1
        let wide = UIGraphicsImageRenderer(size: CGSize(width: 1600, height: 900), format: format).image { c in UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: 1600, height: 900)) }
        let sideways = UIImage(cgImage: try XCTUnwrap(wide.cgImage), scale: 1, orientation: .right)
        let read = await PickedPhoto.read(try XCTUnwrap(sideways.jpegData(compressionQuality: 0.9)))
        let photo = try XCTUnwrap(read)
        XCTAssertEqual(photo.preview.size, CGSize(width: 900, height: 1125))
        XCTAssertTrue(photo.cropped)
        let none = await PickedPhoto.read(Data("not an image".utf8))
        XCTAssertNil(none)
    }
}

final class APITests: XCTestCase {
    func testSessionToken() {
        XCTAssertEqual(API.sessionToken("sp_next=; Path=/, sp_session=a.b-c_d; Path=/; HttpOnly"), "a.b-c_d")
        XCTAssertNil(API.sessionToken("other=1"))
        XCTAssertNil(API.sessionToken(nil))
    }
    func testServerMessagesFitThePhone() {
        XCTAssertEqual(API.forPhone("Profile limit reached (1 on the Free plan). Upgrade to add more."), "Profile limit reached (1 on the Free plan).")
        XCTAssertEqual(API.forPhone("Reconnect it on the Users page."), "Reconnect it in the Account tab.")
        XCTAssertNil(API.forPhone(""))
    }
    func testConnectResults() {
        XCTAssertNil(Network.youtube.connectProblem(URL(string: "lahlahpost://connected?platform=youtube&status=connected")!))
        XCTAssertNotNil(Network.youtube.connectProblem(URL(string: "lahlahpost://connected?platform=youtube&status=denied")!))
        XCTAssertNil(Network.facebook.connectProblem(URL(string: "lahlahpost://connected?platform=facebook&status=select-page")!), "the app asks for the Page next")
        XCTAssertNotNil(Network.facebook.connectProblem(URL(string: "lahlahpost://connected?platform=facebook&status=no-pages")!))
        XCTAssertNotNil(Network.tiktok.connectProblem(URL(string: "lahlahpost://connected")!))
    }
    func testPostDecodes() throws {
        let s = #"{"request_id":"r","status":"partial","title":"T","scheduled_date":null,"created_at":"2026-12-25T10:00:00.000Z","results":{"instagram":{"status":"failed","error":"No"},"youtube":{"status":"published","url":"https://y"}}}"#
        let p = try JSONDecoder().decode(Post.self, from: Data(s.utf8))
        XCTAssertEqual(p.heading, "Posted to 1 of 2 channels")
        XCTAssertEqual(p.orderedResults.map(\.platform), ["youtube", "instagram"])
        XCTAssertNotNil(p.createdAt.isoDate)
    }
}
