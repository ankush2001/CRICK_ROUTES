import Foundation

/// Where a session's video came from.
enum VideoOrigin: String, Equatable {
    /// Recorded in the app (Capture Coach). Exists only inside the app until it's saved elsewhere.
    case recorded
    /// Picked from Photos, so Photos already has it.
    case picked
}

/// The "Also save new recordings to Photos" setting (Me › Settings › Videos and storage).
enum KeepVideosSettings {
    static let autoSaveRecordingsKey = "videos.autoSaveRecordingsToPhotos"

    /// Off unless the user turned it on.
    static func autoSaveRecordings(in defaults: UserDefaults = DataLocation.defaults) -> Bool {
        defaults.bool(forKey: autoSaveRecordingsKey)
    }

    /// Only videos recorded in the app are copied; picked ones are already in Photos.
    static func shouldAutoSave(origin: VideoOrigin, settingOn: Bool) -> Bool {
        settingOn && origin == .recorded
    }

    /// Plain words for the setting's footer.
    static let storageNote = "Videos you record in Crick Routes are also put in your Photos library. Each one then takes space twice on this phone: once in the app and once in Photos. A slow-motion net session can be over 2 GB. Videos you pick from Photos are already there, so they aren't saved again."

    /// Where the app keeps videos, for Me › Settings.
    static let whereVideosLive = "On this phone, inside the app; not in iCloud backup. Deleting the app deletes them. To keep a video, save it to Photos or export the session."
}
