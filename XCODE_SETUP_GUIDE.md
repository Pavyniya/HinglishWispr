# Complete Xcode Project Setup Guide

## Step 4: Add Package Dependencies

In your **new Xcode project**, follow these steps:

### 1. Open Package Dependencies
- In Xcode, go to **File** → **Add Package Dependencies...**

### 2. Add Each Package (one by one)

Copy and paste each URL into the package URL field:

#### Package 1: gRPC Swift (Google Cloud Speech-to-Text)
```
https://github.com/grpc/grpc-swift
```
- Dependency Rule: **Up to Next Major Version**
- Version: **1.15.0**
- Click **Add Package**
- Select: **GRPC** and **SwiftProtobuf** 
- Click **Add Package**

#### Package 2: AudioKit (Audio Processing)
```
https://github.com/AudioKit/AudioKit
```
- Dependency Rule: **Up to Next Major Version**
- Version: **5.6.0**
- Select: **AudioKit**
- Click **Add Package**

#### Package 3: Alamofire (Networking)
```
https://github.com/Alamofire/Alamofire
```
- Dependency Rule: **Up to Next Major Version** 
- Version: **5.6.0**
- Select: **Alamofire**
- Click **Add Package**

#### Package 4: SwiftyJSON (JSON Handling)
```
https://github.com/SwiftyJSON/SwiftyJSON
```
- Dependency Rule: **Up to Next Major Version**
- Version: **5.0.0**
- Select: **SwiftyJSON**
- Click **Add Package**

#### Package 5: CombineExt (Combine Extensions)
```
https://github.com/CombineCommunity/CombineExt
```
- Dependency Rule: **Up to Next Major Version**
- Version: **1.8.0**
- Select: **CombineExt**
- Click **Add Package**

#### Package 6: KeychainSwift (Secure Storage)
```
https://github.com/evgenyneu/keychain-swift
```
- Dependency Rule: **Up to Next Major Version**
- Version: **20.0.0**
- Select: **KeychainSwift**
- Click **Add Package**

## Step 5: Configure Info.plist Permissions

Your copied `Info.plist` file should already include these, but verify:

```xml
<key>NSMicrophoneUsageDescription</key>
<string>HinglishWispr needs microphone access to transcribe your speech into text.</string>

<key>NSSpeechRecognitionUsageDescription</key>
<string>HinglishWispr uses speech recognition to convert your voice into text in Hindi, Hinglish, and other Indian languages.</string>
```

## Step 6: Build and Test

1. **Clean Build Folder**: Product → Clean Build Folder
2. **Build Project**: ⌘+B
3. **Run on Simulator**: ⌘+R

## Step 7: Fix Any Remaining Issues

If you get build errors:

### Common Fix 1: Missing Imports
Add to any file that needs them:
```swift
import UIKit
import AVFoundation
import AudioKit
import Combine
```

### Common Fix 2: API Key Configuration
Create a `Config.plist` file in your project with:
```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>GoogleCloudAPIKey</key>
    <string>YOUR_GOOGLE_CLOUD_API_KEY_HERE</string>
    
    <key>GoogleCloudProjectID</key>
    <string>YOUR_GOOGLE_CLOUD_PROJECT_ID_HERE</string>
    
    <key>ReverieAPIKey</key>
    <string>YOUR_REVERIE_API_KEY_HERE</string>
    
    <key>ReverieAppID</key>
    <string>YOUR_REVERIE_APP_ID_HERE</string>
</dict>
</plist>
```

## Step 8: Test App Features

Once it builds successfully:

1. ✅ **Launch app** - Should show main interface
2. ✅ **Language selection** - Tap to select different languages  
3. ✅ **Microphone permission** - App should request mic access
4. ✅ **Voice recording** - Tap mic button to start recording
5. ✅ **Settings** - Access settings and configuration options

## Need Help?

If you encounter any issues:

1. **Build Errors**: Check that all package dependencies are properly added
2. **Runtime Crashes**: Verify Info.plist permissions are set
3. **API Errors**: Configure your API keys in Config.plist
4. **Audio Issues**: Test on a physical device (mic access is limited in simulator)

## Next Steps After Setup

1. **Get API Keys**:
   - Google Cloud Speech-to-Text API key
   - Reverie Language Technologies API credentials

2. **Test on Physical Device**: 
   - Connect your iPhone
   - Run the app to test voice recognition

3. **Customize**:
   - Modify supported languages in `SupportedLanguage.swift`
   - Update app colors and branding in SwiftUI views

Your HinglishWispr app is ready to transcribe Hindi, Hinglish, English, Punjabi, Gujarati, and Marathi speech in real-time! 🎤📱