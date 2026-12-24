# SU Student Resident Portal — iOS Xcode Project

This is an iOS app wrapper for the existing live Swaminarayan University Student Resident Portal.

## App start URL

`https://hostelattendance.swaminarayanuniversity.ac.in/student/login`

The app opens directly to the student sign-in page. Main-frame navigation is restricted to the same HTTPS domain and `/student/*` routes; employee, warden, admin, ERP landing, and other non-student routes are blocked.

## What is included

- Native iOS Xcode project (`SUStudentPortal.xcodeproj`)
- SwiftUI app shell and WKWebView
- Native camera permission prompt for the portal's selfie capture (`getUserMedia`)
- Native Core Location bridge exposed as `navigator.geolocation` to the website
- HTTPS-only student-route allowlist
- Persistent WKWebView website data store for cookies and browser storage
- Student authentication keys cleared at a fresh app launch so the student is prompted to sign in again
- App icon based on the Swaminarayan University crest supplied for the app

The web frontend, Express API, and PostgreSQL database remain hosted on your existing website/server. They are not copied into the iOS app.

## Build on macOS with Xcode

**An iOS app cannot be compiled or signed on Windows or Linux. Use a Mac with Xcode installed.**

1. Download and extract `SU_Student_Resident_Portal_iOS.zip` on your Mac.
2. Open `SU_Student_Resident_Portal_iOS/SUStudentPortal.xcodeproj` in Xcode.
3. In the Project Navigator, select **SUStudentPortal** (blue project icon), then select the **SUStudentPortal** app target.
4. Open **Signing & Capabilities**. Select your Apple Developer **Team** and keep **Automatically manage signing** enabled. Change the Bundle Identifier if your Apple Developer account requires a unique one. The default is `in.swaminarayanuniversity.studentportal`.
5. Select an iPhone Simulator or connect an iPhone and select it as the run destination.
6. Choose **Product → Build** (`⌘B`) to compile, or **Product → Run** (`⌘R`) to install and launch on the selected simulator/device.

For a simulator build from Terminal on a Mac, run this from the extracted project folder:

```bash
xcodebuild -project SUStudentPortal.xcodeproj \
  -scheme SUStudentPortal \
  -sdk iphonesimulator \
  -configuration Debug \
  -derivedDataPath ./BuildOutput build
```

The simulator `.app` will be under `BuildOutput/Build/Products/Debug-iphonesimulator/`.

7. To create a distribution build, select **Any iOS Device (arm64)**, then choose **Product → Archive**. In Organizer choose **Distribute App** and follow the App Store Connect or Ad Hoc signing flow.

## Key source paths

```text
SU_Student_Resident_Portal_iOS/
├── SUStudentPortal.xcodeproj/
└── SUStudentPortal/
    ├── SUStudentPortalApp.swift
    ├── ContentView.swift
    ├── StudentPortalWebView.swift
    ├── Info.plist
    └── Assets.xcassets/
        └── AppIcon.appiconset/AppIcon.png
```

- `StudentPortalWebView.swift`: live portal URL, navigation allowlist, camera permission handling, and GPS bridge.
- `Info.plist`: camera, location, photo-library and microphone usage descriptions.
- `Assets.xcassets/AppIcon.appiconset`: iOS app icon.

## Before submitting to the App Store

- Test sign-in, camera capture, GPS/geofence verification, history, and notices on a physical iPhone. Simulator camera/GPS behavior may differ from a real device.
- Confirm your live website's privacy policy is publicly available and matches actual data handling: `https://hostelattendance.swaminarayanuniversity.ac.in/privacypolicy/`.
- Complete the App Privacy questionnaire in App Store Connect accurately.
- Add the Apple Developer signing team and required distribution profile.

## Important

The project was generated and its files/asset catalog/Info.plist were checked in this environment, but it was **not compiled with Xcode** because Xcode and the iOS SDK are only available on macOS. The first real build must be run in Xcode on a Mac.
