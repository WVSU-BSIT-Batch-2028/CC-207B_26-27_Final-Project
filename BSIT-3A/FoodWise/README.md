# FoodWise
### Smart Food Ordering and Meal Recommendation Application

FoodWise is a mobile application developed using Flutter that helps users discover food options, explore food businesses, and make meal decisions based on their preferences and dietary needs.

The application aims to make food discovery more convenient through personalized recommendations, an interactive interface, and AI-assisted food guidance.

---

## Project Contributors

| Member | GitHub |
|---|---|
| Apryl Nine Abella | @apryl9 |
| Ellisa Shammah Bonete | @builtbyelli |
| Grasyl Ann Geocadin | @sylanng |

---

## Project Overview

FoodWise is designed to provide users with a convenient way to explore available food options and manage their food preferences in one application.

It combines mobile application development, cloud-based authentication, content management, and AI integration to deliver a more personalized food discovery experience.

## Key Features

- **Home** – Explore food categories, featured food items, and available food businesses.
- **Food Discovery** – Browse food options and discover meals based on available categories.
- **Favorites** – Save and access preferred food items.
- **Spin Meal** – An interactive feature that helps users decide what meal to choose.
- **AI Assistant** – Provides conversational food-related assistance through Gemini integration.
- **User Authentication** – Register and log in using Supabase authentication.
- **User Profile** – Manage personal account information and profile picture.
- **Dietary Settings** – Manage dietary preferences and restrictions to support more relevant meal recommendations.

## Technologies Used

| Technology | Purpose |
|---|---|
| Flutter | Mobile application development |
| Dart | Application programming language |
| Supabase | Authentication and backend services |
| Sanity CMS | Content management for food businesses, categories, and food items |
| Git & GitHub | Version control and collaboration |

## Project Structure

```text
foodwise/
│
├── android/             # Android application configuration
├── assets/              # Images, icons, and other resources
├── foodwise_sanity/     # Sanity CMS project
├── lib/                 # Main Flutter application source
├── ml/                  # Machine learning resources
├── web/                 # Web platform configuration
├── windows/             # Windows platform configuration
│
├── pubspec.yaml         # Flutter dependencies
├── pubspec.lock         # Dependency lock file
├── .gitignore           # Git exclusion rules
└── README.md            # Project documentation
```

## Installation and Setup

### Prerequisites

Before running FoodWise, make sure you have installed:

- Flutter SDK
- Dart SDK
- Android Studio or Visual Studio Code
- Android SDK and an emulator or physical Android device
- Git
- Node.js and npm (for Sanity CMS development)

### 1. Clone the Repository

```bash
git clone https://github.com/builtbyelli/CC-207B_26-27_Final-Project.git
```

Navigate to the project directory:

```bash
cd FoodWise
```

### 2. Install Flutter Dependencies

```bash
flutter pub get
```

### 3. Configure Supabase

FoodWise uses Supabase for authentication and backend services.

Configure the following values using your Supabase project credentials:

- `SUPABASE_URL`
- `SUPABASE_PUBLISHABLE_KEY`

### 4. Configure Sanity CMS

FoodWise uses Sanity as its content management system.

**Project Configuration:**

- Project ID: `qc02mkxm`
- Dataset: `production`

Navigate to the Sanity project:

```bash
cd foodwise_sanity
```

Install the dependencies:

```bash
npm install
```

Start the Sanity Studio:

```bash
npm run dev
```

Return to the Flutter project directory before running the mobile application.

### 5. Run the Application

Run FoodWise using your configured Supabase and Sanity values:

```bash
flutter run \
  --dart-define=SUPABASE_URL=YOUR_SUPABASE_URL \
  --dart-define=SUPABASE_PUBLISHABLE_KEY=YOUR_SUPABASE_PUBLISHABLE_KEY \
  --dart-define=SANITY_PROJECT_ID=qc02mkxm \
  --dart-define=SANITY_DATASET=production
```

### Development Workflow

1. Create a feature branch.
2. Implement the assigned feature or improvement.
3. Test the changes locally.
4. Run Flutter analysis.
5. Commit and push the changes.
6. Submit a pull request for review.
7. Merge approved changes into the main branch.

## 🎯 Project Objective

FoodWise aims to make food discovery and meal selection more accessible and convenient by combining personalized food preferences, organized food content, and intelligent assistance in a single mobile application.

---

**FoodWise — Discover Food. Explore Choices. Eat Wisely.**