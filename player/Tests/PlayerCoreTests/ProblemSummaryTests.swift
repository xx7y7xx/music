import Testing
import Foundation
@testable import PlayerCore

@Suite("问题统计（合并口径）")
struct ProblemSummaryTests {

    private func track(
        _ name: String,
        title: String? = nil,
        artist: String? = nil,
        album: String? = nil,
        year: Int? = nil,
        trackNumber: Int? = nil,
        genre: String? = nil,
        issue: String? = nil,
        hasLRC: Bool = true,
        folderHasImage: Bool = true,
        embeddedCover: Bool = false,
        duration: Double? = 200
    ) -> Track {
        Track(
            relativePath: "A/\(name)",
            fileName: name,
            format: .flac,
            title: title,
            artist: artist,
            album: album,
            year: year,
            trackNumber: trackNumber,
            genre: genre,
            duration: duration,
            fileSize: 100,
            modifiedAt: 0,
            hasEmbeddedCover: embeddedCover,
            parseIssue: issue,
            hasLRC: hasLRC,
            folderHasImage: folderHasImage
        )
    }

    @Test func completeTrackMatchesNoCategory() {
        let t = track("ok.flac", title: "歌", artist: "人", album: "专", year: 2001, trackNumber: 1, genre: "流行")
        #expect(!t.hasProblem)
        #expect(t.problemLabels.isEmpty)
        for category in ProblemCategory.allCases {
            #expect(!category.matches(t), "complete track should not match \(category)")
        }
    }

    @Test func categoriesCountFieldsCoverLyricsAndMerge() {
        let complete = track("ok.flac", title: "歌", artist: "人", album: "专", year: 2001, trackNumber: 1, genre: "流行")
        let missingGenreLyricsCover = track("b.flac", title: "歌", artist: "人", album: "专", year: 2001, trackNumber: 1, hasLRC: false, folderHasImage: false, embeddedCover: false)
        let untagged = track("c.flac", hasLRC: false, folderHasImage: false)
        let broken = track("d.flac", issue: "ID3v2.2 标签版本不支持", hasLRC: false, folderHasImage: false)

        let summary = ProblemSummary(tracks: [complete, missingGenreLyricsCover, untagged, broken])

        #expect(summary.totalTracks == 4)
        #expect(summary.problemTrackCount == 3) // 后三首；按曲目去重
        #expect(summary.count(.parseIssue) == 1)
        #expect(summary.count(.untagged) == 1) // broken 不算 untagged
        #expect(summary.count(.title) == 1)    // 只有 untagged 计入（broken 排除）
        #expect(summary.count(.genre) == 2)    // missingGenreLyricsCover + untagged
        #expect(summary.count(.cover) == 2)    // missingGenreLyricsCover + untagged（broken 排除）
        #expect(summary.count(.lyrics) == 2)   // 同上
    }

    @Test func untaggedRequiresAllSixFieldsMissingAndNoParseIssue() {
        let partial = track("p.flac", title: "只有标题")
        #expect(!ProblemCategory.untagged.matches(partial))
        #expect(ProblemCategory.title.matches(partial) == false)
        #expect(ProblemCategory.genre.matches(partial))

        let none = track("n.flac")
        #expect(ProblemCategory.untagged.matches(none))

        let broken = track("e.flac", issue: "坏")
        #expect(!ProblemCategory.untagged.matches(broken))
        #expect(ProblemCategory.parseIssue.matches(broken))
    }

    @Test func embeddedOrFolderImageCountsAsHavingCover() {
        let embedded = track("e1.flac", title: "t", artist: "a", album: "b", year: 2001, trackNumber: 1, genre: "g", folderHasImage: false, embeddedCover: true)
        let folderImage = track("e2.flac", title: "t", artist: "a", album: "b", year: 2001, trackNumber: 1, genre: "g", folderHasImage: true, embeddedCover: false)
        #expect(!ProblemCategory.cover.matches(embedded))
        #expect(!ProblemCategory.cover.matches(folderImage))
        #expect(!embedded.hasProblem)
        #expect(!folderImage.hasProblem)
    }
}
