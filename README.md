# Reelary

![](assets/cover.png)

Reelary is a Flutter app to extract recipes and places from Instagram Reels and TikTok videos using Gemini API, with Material Design 3 UI and folder-based organization.

> [!CAUTION]
> **DISCLAIMER: DEMONSTRATION PURPOSES ONLY**
> This application is strictly for educational and demonstration purposes. It is **NOT** intended to be run or distributed as it may infringe on Instagram's and TikTok's Terms of Use. Use at your own risk.

## ✨ Features

- 📱 **One library for everything**: Each saved post is one item that can hold a recipe, places, a workout, events, and books/films/music/games
- ✨ **Auto or chosen type**: Gemini fills every section it clearly finds, or only the type you pick when saving
- 🗺️ **Interactive Maps**: View all saved places on Google Maps with navigation
- 📁 **Collections**: Group items into emoji collections; an item can be in several
- 🎨 **Material Design 3**: Modern, beautiful UI with dark mode support
- ✅ **Tick things off**: Recipe steps, workout exercises, and books or films you have finished
- 📅 **Events**: Add saved events to your calendar
- 💾 **Local Storage**: All data stored locally with SQLite
- 🌙 **Dark Mode**: Automatic theme switching based on system preferences

## Setup Instructions

### Prerequisites

**Required:** RapidAPI Instagram Downloader API - For downloading Instagram videos cross-platform

**TikTok:** No key needed — downloaded via the free [tikwm.com](https://www.tikwm.com) API (rate-limited to ~1 request/second)

### App Setup

1.  **Initialize Flutter Project**
    Since this is a new project, you need to generate the platform-specific files (Android/iOS). Run the following command in your terminal:
    ```bash
    flutter create .
    ```

2.  **Configure Android Manifest**
    The app uses the `receive_sharing_intent` package to handle shared Instagram/TikTok links, images, videos and .cook files.
    After running `flutter create .`, check `android/app/src/main/AndroidManifest.xml`.
    Ensure the following `<intent-filter>` is present inside the `<activity>` tag:

    ```xml
    <intent-filter>
        <action android:name="android.intent.action.SEND" />
        <category android:name="android.intent.category.DEFAULT" />
        <data android:mimeType="text/plain" />
    </intent-filter>
    ```
    
    *Note: I have already created this file for you, but `flutter create` might overwrite it or require you to merge changes.*

3.  **API Keys Configuration**
    
    **a) Gemini API Key**
    Get your Gemini API key from [Google AI Studio](https://makersuite.google.com/app/apikey).
    
    **b) RapidAPI Key**
    1. Sign up at [RapidAPI](https://rapidapi.com/)
    2. Subscribe to [Instagram Premium API 2023](https://rapidapi.com/sainikhilmaremanda-jgDbPvTvR/api/instagram-premium-api-2023) (has free tier)
    3. Copy your API key from the dashboard
    
    **c) Google Maps API Key**
    1. Go to [Google Cloud Console](https://console.cloud.google.com/)
    2. Create a new project or select an existing one
    3. Enable the Maps SDK for Android and iOS
    4. Create credentials (API Key)
    5. Restrict the API key to your app's package name for security
    
    **For Android:** Open `android/app/src/main/AndroidManifest.xml` and replace `YOUR_API_KEY_HERE`:
    ```xml
    <meta-data
        android:name="com.google.android.geo.API_KEY"
        android:value="YOUR_GOOGLE_MAPS_API_KEY" />
    ```
    
    **For iOS:** Open `ios/Runner/AppDelegate.swift` and replace `YOUR_API_KEY_HERE`:
    ```swift
    GMSServices.provideAPIKey("YOUR_GOOGLE_MAPS_API_KEY")
    ```
    
    **d) Update .env file**
    Open the `.env` file in the root directory and add your keys:
    ```
    GEMINI_API_KEY=your_gemini_key_here
    RAPIDAPI_KEY=your_rapidapi_key_here
    RAPIDAPI_HOST=instagram-premium-api-2023.p.rapidapi.com
    INSTAGRAM_POST_INFO_ENDPOINT=/v1/post_info
    ```

4.  **Run the App**
    ```bash
    flutter run
    ```

## How to Use

### Saving
-   **Share to App**: Share an Instagram Reel, a TikTok video, photos, videos or .cook files to Reelary, choose a type (or leave it on Auto) and tap Save
-   **Add button**: Paste a link (one on your clipboard is filled in), or pick photos, videos or .cook files
-   **Read again**: Re-run Gemini on an item's saved media, for everything or one type only

### Browsing
-   **Filters**: Chips for each kind of section saved, with a second row by meal type, city, workout focus, kind of title, or upcoming/past events
-   **Search**: Looks through titles, ingredients, places, titles and the transcript
-   **Editing**: Edit, remove or add any section; recipes are edited as Cooklang text
