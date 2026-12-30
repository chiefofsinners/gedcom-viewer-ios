//
//  GEDCOM_ViewerTests.swift
//  GEDCOM ViewerTests
//
//  Created by Alun Lewis on 13/10/2025.
//

import Foundation
import Testing
@testable import GEDCOM_Viewer

struct GedcomParserNameTests {
    private let parser = GedcomParser()

    @Test func usesFirstNameRecordWhenMultiplePresent() throws {
        let gedcom = """
            0 HEAD
            0 @I1@ INDI
            1 NAME John /Smith/
            2 TYPE aka
            1 NAME James /Smyth/
            2 TYPE birth
            2 GIVN James
            2 SURN Smyth
            0 TRLR
            """
        let data = Data(gedcom.utf8)
        let parsed = try parser.parse(data: data)
        let individual = try #require(parsed.individuals.values.first)
        #expect(individual.fullName == "John Smith")
    }
}

struct GedcomParserTitleTests {
    private let parser = GedcomParser()

    @Test func usesTitleDirectlyUnderIndividual() throws {
        let gedcom = """
            0 HEAD
            0 @I1@ INDI
            1 NAME John /Smith/
            1 TITL Duke of Example
            0 TRLR
            """
        let parsed = try parser.parse(data: Data(gedcom.utf8))
        let individual = try #require(parsed.individuals.values.first)
        #expect(individual.title == "Duke of Example")
        #expect(individual.displayName == "John Smith (Duke of Example)")
    }

    @Test func ignoresMediaObjectTitle() throws {
        let gedcom = """
            0 HEAD
            0 @I1@ INDI
            1 NAME John /Smith/
            1 OBJE
            2 FILE headstone.jpg
            2 TITL Find a Grave memorial
            0 TRLR
            """
        let parsed = try parser.parse(data: Data(gedcom.utf8))
        let individual = try #require(parsed.individuals.values.first)
        #expect(individual.title == nil)
        #expect(individual.displayName == "John Smith")
    }

    @Test func mediaObjectTitleDoesNotReplaceIndividualTitle() throws {
        let gedcom = """
            0 HEAD
            0 @I1@ INDI
            1 NAME John /Smith/
            1 TITL Duke of Example
            1 OBJE
            2 FILE portrait.jpg
            3 FORM jpg
            3 TITL Portrait of John
            1 BIRT
            2 DATE 1 Jan 1900
            2 OBJE
            3 FILE certificate.jpg
            3 TITL Birth certificate
            0 TRLR
            """
        let parsed = try parser.parse(data: Data(gedcom.utf8))
        let individual = try #require(parsed.individuals.values.first)
        #expect(individual.title == "Duke of Example")
    }
}

struct GedcomParserNoteTests {
    private let parser = GedcomParser()

    @Test func ignoresMediaAndSourceNotes() throws {
        let gedcom = """
            0 HEAD
            0 @I1@ INDI
            1 NAME John /Smith/
            1 NOTE Kept bees.
            2 CONT Lived by the sea.
            1 OBJE
            2 FILE headstone.jpg
            2 NOTE Photo is blurry.
            3 CONT Taken in winter.
            1 SOUR @S1@
            2 NOTE Page is torn.
            3 CONC Hard to read.
            1 BIRT
            2 DATE 1 Jan 1900
            2 SOUR @S1@
            3 NOTE Entry is smudged.
            4 CONT Checked twice.
            0 TRLR
            """
        let parsed = try parser.parse(data: Data(gedcom.utf8))
        let individual = try #require(parsed.individuals.values.first)
        #expect(individual.notes == ["Kept bees.\nLived by the sea."])
        #expect(individual.birth?.notes == [])
    }

    /// Events the app does not model still surface their notes on the individual.
    @Test func keepsNotesFromOtherSubstructures() throws {
        let gedcom = """
            0 HEAD
            0 @I1@ INDI
            1 NAME John /Smith/
            1 IMMI
            2 NOTE Arrived by ship.
            0 TRLR
            """
        let parsed = try parser.parse(data: Data(gedcom.utf8))
        let individual = try #require(parsed.individuals.values.first)
        #expect(individual.notes == ["Arrived by ship."])
    }
}

struct GedcomParserEventDateTests {
    private let parser = GedcomParser()

    @Test func ignoresSourceCitationRecordingDateForEventDate() throws {
        let gedcom = """
            0 HEAD
            0 @I1@ INDI
            1 NAME Charles /Hafner/
            1 DEAT
            2 DATE 21 Oct 2016
            2 PLAC West Chester, Pa
            2 SOUR @S49@
            3 DATA
            4 TEXT Charles P. Hafner Jr., 56, passed away on Friday, Oct. 21, 2016.
            4 DATE 24 Oct 2016
            0 TRLR
            """
        let parsed = try parser.parse(data: Data(gedcom.utf8))
        let individual = try #require(parsed.individuals.values.first)
        #expect(individual.death?.date == "21 Oct 2016")
    }

    @Test func usesEventDateWhenMultipleSourceCitationsPresent() throws {
        let gedcom = """
            0 HEAD
            0 @I1@ INDI
            1 NAME John /Doe/
            1 DEAT
            2 DATE 21 Jun 1977
            2 SOUR @S1@
            3 DATA
            4 DATE 22 Jun 1977
            2 SOUR @S2@
            3 DATA
            4 DATE 23 Jun 1977
            0 TRLR
            """
        let parsed = try parser.parse(data: Data(gedcom.utf8))
        let individual = try #require(parsed.individuals.values.first)
        #expect(individual.death?.date == "21 Jun 1977")
    }

    @Test func ignoresSourceCitationRecordingDateForMarriageDate() throws {
        let gedcom = """
            0 HEAD
            0 @F1@ FAM
            1 MARR
            2 DATE 1 Mar 1975
            2 SOUR @S1@
            3 DATA
            4 DATE 1 Mar 1975
            2 SOUR @S2@
            3 DATA
            4 DATE 2 Mar 1975
            2 SOUR @S3@
            3 DATA
            4 DATE 2 Mar 1975
            0 TRLR
            """
        let parsed = try parser.parse(data: Data(gedcom.utf8))
        let family = try #require(parsed.families.values.first)
        #expect(family.marriage?.date == "1 Mar 1975")
    }

    /// Real-world regression for the reported bug, using the Familie Anton export.
    /// Walter Peter Bohe's death has a source citation whose recording date is
    /// 4 Dec 2014; the actual death date is 21 Dec 1933 and must win.
    @Test func usesEventDateNotCitationDateInAntonReferenceFile() throws {
        let fileURL = try referenceGedcomFiles(file: #filePath)
            .appendingPathComponent("Familie_Anton_05032026.ged")
        let parsed = try parser.parse(data: try Data(contentsOf: fileURL))

        let walter = try #require(parsed.individuals.values.first { $0.gedcomId == "I1" })
        #expect(walter.fullName == "Walter Peter Bohe")
        #expect(walter.birth?.date == "18 Nov 1873")
        #expect(walter.death?.date == "21 Dec 1933")
        // The occupation event carries only a citation recording date (20 Nov 2014),
        // which must not surface as the occupation's own date.
        let occupation = walter.timeline.first { $0.tag == "OCCU" }
        #expect(occupation?.event.date == nil)
    }

    private func referenceGedcomFiles(file: StaticString) throws -> URL {
        let repositoryRoot = URL(fileURLWithPath: "\(file)")
            .deletingLastPathComponent() // GEDCOM ViewerTests
            .deletingLastPathComponent() // GEDCOM Viewer
            .deletingLastPathComponent() // Repository root
        return repositoryRoot
            .appendingPathComponent("Reference")
            .appendingPathComponent("GEDCOM Files")
    }
}

struct GedcomStreamingDecodeTests {
    private let parser = GedcomParser()

    /// Lines are decoded lazily off an 8 KB header window rather than from one whole-file
    /// string, so generate well past that boundary to confirm nothing is dropped across it.
    @Test func parsesContentLargerThanHeaderWindow() throws {
        var text = "0 HEAD\n1 CHAR UTF-8\n"
        let count = 1_000
        for index in 1...count {
            text += "0 @I\(index)@ INDI\n1 NAME Person\(index) /Surname\(index)/\n"
        }
        text += "0 TRLR\n"

        let data = Data(text.utf8)
        #expect(data.count > 8_192, "Fixture should exceed the header window")

        let parsed = try parser.parse(data: data)
        let names = Set(parsed.individuals.values.map(\.fullName))
        #expect(parsed.individuals.count == count)
        #expect(names.contains("Person1 Surname1"))
        #expect(names.contains("Person\(count) Surname\(count)"))
    }

    @Test func stripsUTF8ByteOrderMark() throws {
        let data = Data([0xEF, 0xBB, 0xBF]) + Data("0 HEAD\n0 @I1@ INDI\n1 NAME Jane /Roe/\n0 TRLR\n".utf8)
        let parsed = try parser.parse(data: data)
        #expect(parsed.individuals.values.first?.fullName == "Jane Roe")
    }

    /// "1 CHAR ANSI" selects windows-1252; 0xE9 must decode to é, not a replacement char.
    @Test func decodesDeclaredWindows1252Charset() throws {
        var data = Data("0 HEAD\n1 CHAR ANSI\n0 @I1@ INDI\n1 NAME Ren".utf8)
        data.append(0xE9)
        data += Data("e /Beaumont/\n0 TRLR\n".utf8)

        let parsed = try parser.parse(data: data)
        #expect(parsed.individuals.values.first?.fullName == "Renée Beaumont")
    }

    @Test func decodesUTF16WithByteOrderMark() throws {
        let text = "0 HEAD\n1 CHAR UNICODE\n0 @I1@ INDI\n1 NAME Zoë /Fär/\n0 TRLR\n"
        var data = Data([0xFF, 0xFE])
        for unit in Array(text.utf16) {
            data.append(UInt8(unit & 0xFF))
            data.append(UInt8(unit >> 8))
        }

        let parsed = try parser.parse(data: data)
        #expect(parsed.individuals.values.first?.fullName == "Zoë Fär")
    }

    @Test(arguments: ["\n", "\r\n", "\r"])
    func handlesEveryLineEndingStyle(terminator: String) throws {
        let lines = ["0 HEAD", "0 @I1@ INDI", "1 NAME Ada /Byron/", "0 TRLR"]
        let parsed = try parser.parse(data: Data(lines.joined(separator: terminator).utf8))
        #expect(parsed.individuals.values.first?.fullName == "Ada Byron")
    }

    @Test func handlesEmptyData() throws {
        let parsed = try parser.parse(data: Data())
        #expect(parsed.individuals.isEmpty)
    }
}

struct GedcomParserEncodingTests {
    private let parser = GedcomParser()

    @Test func parsesReferenceGedcomFiles() throws {
        let directory = try referenceDirectory()
        for fileName in Self.referenceFileNames {
            let fileURL = directory.appendingPathComponent(fileName)
            let data = try Data(contentsOf: fileURL)
            let parsed = try parser.parse(data: data, sourceIdentifier: fileName)
            #expect(!parsed.individuals.isEmpty, "Expected to decode individuals from \(fileName)")
        }
    }

    private static let referenceFileNames = [
        "English+Tudor+Royal+Family.ged",
        "Lord+of+the+Rings+Family+Tree.ged",
        "TGC551.ged",
        "TGC551LF.ged",
        "TGC55C.ged",
        "TGC55CLF.ged"
    ]

    private func referenceDirectory(file: StaticString = #filePath) throws -> URL {
        let fileURL = URL(fileURLWithPath: "\(file)")
        let repositoryRoot = fileURL
            .deletingLastPathComponent() // GEDCOM ViewerTests
            .deletingLastPathComponent() // GEDCOM Viewer
            .deletingLastPathComponent() // Repository root
        let directory = repositoryRoot
            .appendingPathComponent("Reference")
            .appendingPathComponent("GEDCOM Files")

        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: directory.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw NSError(domain: "GedcomParserEncodingTests", code: 1, userInfo: [NSLocalizedDescriptionKey: "Missing Reference/GEDCOM Files directory"])
        }
        return directory
    }
}
