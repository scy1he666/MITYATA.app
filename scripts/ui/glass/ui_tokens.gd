extends RefCounted
## Single source of truth for the MITYATA "Dark Automotive Glass" interface.
## Screens read colours and surface strengths from here instead of hard-coding them.

# Base palette from the design brief.
const BACKGROUND := Color("#101820")
const GLASS_PRIMARY := Color("#182838")
const GLASS_SECONDARY := Color("#26394A")
const TEXT_PRIMARY := Color("#F2F6FA")
const TEXT_SECONDARY := Color("#9EADBC")
# Main accent is the garage neon pink; every accent in the UI (selection, focus, primary buttons) uses it.
const ACCENT := Color("#ff2e63")
const ACTIVE := Color("#ff6c8c")

# Status colours kept for warnings and dangerous actions only.
const DANGER := Color("#ff5848")
const DANGER_SOFT := Color("#ff806d")
const SUCCESS := Color("#82e9bc")

# Glass surfaces: alpha depends on how much the surface must stay readable over the 3D scene.
const SURFACE_ALPHA_HIGH := 0.92   # panels that hold text and controls
const SURFACE_ALPHA_MID := 0.85    # cards and pickers over the scene
const SURFACE_ALPHA_LOW := 0.55    # keycaps and subtle chips
const SCRIM := Color(0.004, 0.012, 0.024, 0.55)  # dims the scene behind dialogs
const HAIRLINE := Color(0.75, 0.85, 1.0, 0.18)    # thin outline of a glass surface
const HIGHLIGHT := Color(1.0, 1.0, 1.0, 0.06)      # light edge on the top of a surface

# Radii and spacing in logical pixels.
const RADIUS_SMALL := 8.0
const RADIUS_CARD := 12.0
const RADIUS_PANEL := 20.0
const SPACE := 12.0

# Animation timings in seconds.
const TIME_FAST := 0.12
const TIME_BASE := 0.22

# Derived colours.
static func glass(tint: Color, alpha: float) -> Color:
	return Color(tint, alpha)
