# WebsuPark
### A Computer Vision-Assisted Vehicle Monitoring and Parking Verification System

## About the Project

**WebsuPark** is a vehicle monitoring and parking verification system developed for the West Visayas State University (WVSU) Main Campus. It aims to help the University Safety and Security Office manage vehicle passes, monitor parking areas, and verify whether vehicles are parked in their assigned locations.

The system uses computer vision to assist security personnel in recognizing vehicle pass colors and reading printed pass numbers. It also provides separate interfaces for drivers, security guards, and head security personnel.

## Objectives

- Improve the monitoring of vehicles entering and parking within the campus.
- Help security guards verify vehicle passes and assigned parking areas.
- Provide an overview of parking availability and occupancy.
- Maintain organized vehicle, pass, and violation records.
- Support more efficient parking management through computer vision-assisted recognition.

## User Roles and Features

### Driver
- View registered vehicle and pass information.
- Check assigned parking areas.
- View parking availability.
- View reported violations.
- Access vehicle pass renewal features.

### Security Guard
- Scan or manually enter vehicle pass numbers.
- View vehicle and owner information.
- Verify whether a vehicle is parked in its assigned area.
- Record vehicle entry and exit information.
- Report parking violations.

### Head Security
- View the central parking dashboard.
- Manage vehicle and pass records.
- Monitor parking area occupancy.
- Review and manage reported violations.
- Monitor Yellow Pass holders and outside vehicles.

## Technologies Used

| Technology | Purpose |
|---|---|
| Flutter | User interface development |
| Dart | Application programming language |
| Firebase Authentication | User authentication |
| Cloud Firestore | Database and data storage |
| Teachable Machine | Training the vehicle pass color recognition model |
| Tesseract.js | Optical character recognition (OCR) for printed pass numbers |
| Git and GitHub | Version control and team collaboration |
| Visual Studio Code | Development environment |

## Computer Vision Features

WebsuPark uses two recognition features:

1. **Vehicle Pass Color Recognition** – A model trained using Teachable Machine helps identify vehicle pass colors and categories.
2. **Pass Number Recognition (OCR)** – Tesseract.js is used to recognize printed characters and numbers from vehicle passes.

These features assist security guards during vehicle pass verification.

## Getting Started

### Prerequisites

Before running the project, make sure you have installed:

- Flutter SDK
- Dart SDK
- Visual Studio Code
- Google Chrome
- Git

### Installation

1. Clone the repository:

   ```bash
   git clone https://github.com/yna21/CC-207B_26-27_Final-Project.git
   ```

2. Navigate to the project folder:

   ```bash
   cd CC-207B_26-27_Final-Project/BSIT-3A/WEBSUPARK
   ```

3. Install the project dependencies:

   ```bash
   flutter pub get
   ```

4. Configure Firebase and enable the **Email/Password** sign-in provider in
   Firebase Authentication. Use the same Firebase project for Authentication
   and Cloud Firestore.

   Driver accounts can be created from the app's registration screen. Staff
   accounts must be created by an administrator in Firebase Authentication,
   then given a profile document at `users/{uid}` with `role` set to `guard`
   or `headSecurity`.

   Publish the repository's `firestore.rules` so authenticated users can
   create only their own driver profile:

   ```bash
   firebase deploy --only firestore:rules
   ```

5. Run the application in Chrome:

   ```bash
   flutter run -d chrome --dart-define-from-file=firebase_config.json
   ```

**Note:** Firebase configuration is required for features that depend on Firebase services. Make sure the appropriate configuration is available before running the application.

## Development Team

Developed by BSIT 3-A students of the College of Information and Communications Technology, West Visayas State University.

| Member | Responsibility |
|---|---|
| Yana | Shared data, Firebase Integration, & Login Interface |
| Ellen | Security Guard Interface |
| Jose | Driver Interface |
| Mark | Head Security Interface |

## Academic Project

This project was developed as part of the requirements for final project **CC 207B – Applications Development and Emerging Technologies** at West Visayas State University.
