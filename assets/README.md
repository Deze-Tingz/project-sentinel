# Sentinel Security Assets

This directory contains all production assets for the Sentinel Security Platform.

## Directory Structure

```
assets/
├── models/          # TensorFlow Lite models
├── images/          # Application images and branding
├── icons/           # Icon files for UI and system tray
├── animations/      # Lottie animations for UI
├── rules/           # YARA rule files
└── fonts/           # Custom fonts (Inter)
```

## Production Assets Needed

### Models (ML)
- `sentinel_threat_detector_v1.0.0.tflite` - Main ML model (15MB)
- `model_metadata.json` - Model information and version
- `feature_config.json` - Feature extraction configuration

### Icons
- `sentinel_logo.png` - Main application logo (multiple sizes)
- `sentinel_tray.ico` - System tray icon (Windows ICO format)
- `app_icon.ico` - Application icon for Windows

### Images
- `sentinel_orb_glow.png` - Orb glow effect texture
- `background_pattern.png` - UI background pattern
- `splash_screen.png` - Application splash screen

### Animations
- `scanning_particles.json` - Lottie animation for scanning
- `threat_detected.json` - Alert animation
- `orb_pulse.json` - Orb pulsing animation

### Rules
- `windows_malware.yar` - Windows malware detection rules
- `generic_threats.yar` - Generic threat patterns
- `custom_rules.yar` - Sentinel-specific rules

### Fonts
- `Inter-Regular.ttf` - Primary UI font
- `Inter-Bold.ttf` - Bold variant for headings

## Asset Guidelines

### Icons
- High DPI support (1x, 2x, 3x variants)
- Consistent Sentinel branding (cyan accent color)
- Vector-based where possible

### Images
- WebP format for web assets
- PNG for transparency requirements
- Optimized file sizes

### Animations
- Lottie JSON format for vector animations
- 60fps maximum for smooth performance
- Small file sizes (<100KB each)

### Models
- TensorFlow Lite INT8 quantized format
- Signed with Sentinel security keys
- Version metadata included

## Security Considerations

- All assets are read-only at runtime
- No executable content in asset files
- Integrity checking for critical assets
- Signed models with cryptographic verification