# Wasl Project UI/UX Guidelines & Architectural Rules

## 1. Mandatory Responsive Design (Zero-Prompt Rule)
- **ALL UI screens, widgets, dialogs, and overlays MUST be 100% responsive** across:
  - Mobile Phones (Android & iOS) `< 600px`
  - Tablets & Foldables `600px - 1024px`
  - Laptops, Desktops, & Web `> 1024px`
- Large screens must have max-width constraints (`ResponsiveContentContainer`) — never let cards, forms, or Quran views awkwardly stretch horizontally.

## 2. Mandatory Multi-Orientation (Portrait & Landscape Support)
- **Every screen and modal MUST work seamlessly in BOTH Portrait and Landscape** orientations on mobile, tablet, and desktop.
- Prevent vertical pixel overflows on short landscape screens by using `SingleChildScrollView`, `LayoutBuilder`, and adaptive element scaling.
- Use `context.isLandscape` and `context.isPortrait` from `lib/core/utils/responsive.dart`.

## 3. Design Aesthetic & Palette (Strict Brand Identity)
- **Style**: Clean, Minimalist, Modern, Tech-Forward.
- **NO Gold**: Strictly avoid yellow/gold accents or heavy traditional ornaments.
- **Color Palette (Derived from Wasl Ribbon Logo)**:
  - Deep Navy Slate: `#1E3A52`
  - Oceanic Teal: `#2C5364`
  - Brand Teal: `#38A3A5`
  - Mint Highlight: `#5CBDB9`
  - Clean Background: `#F8FAFC`
- **Typography**: Clean Geometric Sans (`GoogleFonts.plusJakartaSans`) + `UthmanicNeo` for Arabic text.

## 4. Technology Stack
- **Framework**: Flutter.
- **Meeting Engine**: LiveKit RTC (`livekit_client`).
