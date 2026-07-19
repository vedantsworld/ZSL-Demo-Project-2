extends Reference
class_name Palette

# ---------------------------------------------------------------------------
# A deliberately constrained retro palette. Every act pulls from one band so
# the three zones read as distinct places while sharing one visual language.
# ---------------------------------------------------------------------------

# --- Leopard (constant across all acts: the lineage is the through-line) ---
const FUR_BASE    = Color("d9a441")
const FUR_LIGHT   = Color("f2d89a")
const FUR_SHADOW  = Color("a97a2c")
const ROSETTE     = Color("4a2f16")
const OUTLINE     = Color("2b1a0c")
const EYE         = Color("1a1008")

# --- Act 1: winter (cool blues / whites / dark pine) ---
const SNOW        = Color("f2f7fb")
const SNOW_DEEP   = Color("dce8f3")
const SNOW_SHADOW = Color("c2d6e8")
const ICE         = Color("9dc2de")
const PINE_DARK   = Color("16302a")
const PINE        = Color("27513f")
const PINE_LIGHT  = Color("366b52")
const BARK        = Color("3a2a1e")
const NIGHT_TINT  = Color(0.10, 0.16, 0.32, 0.62)
const DEN_ROCK    = Color("5c6672")
const DEN_DARK    = Color("2e353d")

# --- Prey ---
const HARE        = Color("f6fafd")
const HARE_SHADE  = Color("cddced")
const DEER        = Color("8a6238")
const DEER_LIGHT  = Color("b08a5c")
const BLOOD       = Color("8c2f2f")

# --- Act 2: industrial (harsh greys / caution yellows / muddy browns) ---
const ASPHALT     = Color("3c3f45")
const ASPHALT_ALT = Color("484c54")
const ROAD_LINE   = Color("e8d97a")
const CONCRETE    = Color("6e7278")
const MUD         = Color("4d3f30")
const MUD_LIGHT   = Color("6b5942")
const RUST        = Color("8a4a24")
const CAUTION     = Color("e8b93a")
const STEEL       = Color("9aa0a8")
const STEEL_DARK  = Color("5a6068")
const CAR_COLORS  = [
	Color("d94f3d"), Color("3d7fd9"), Color("e8c04a"),
	Color("d9d9d9"), Color("53b06a"), Color("a04ad9")
]

# --- Act 3: border zone (dark greys, deep shadow) ---
const NIGHT_DEEP  = Color("0d1117")
const NIGHT_MID   = Color("161c24")
const SHADOW      = Color(0.02, 0.03, 0.06, 0.86)
const WIRE        = Color("8d949c")
const TRAP_HOT    = Color("d93b3b")
const GRASS_TALL  = Color("24512f")
const GRASS_TIP   = Color("357a44")
const RIVER_ICE   = Color("6f93b5")
const RIVER_DARK  = Color("28405c")

# --- Sanctuary / epilogue (lush) ---
const SPRING_SKY  = Color("bfe8d8")
const SPRING_GRND = Color("4fa05e")
const SPRING_MID  = Color("357a44")
const SPRING_LIT  = Color("7fc86a")
const BLOSSOM     = Color("f0a0c0")
const BLOSSOM_LT  = Color("f8cfe0")

# --- Threat / UI ---
const ALERT       = Color("e04b3c")
const ALERT_DIM   = Color("6b2a24")
const LIGHT_CONE  = Color(1.0, 0.94, 0.62, 0.20)
const LIGHT_CORE  = Color(1.0, 0.97, 0.80, 0.34)
const HUMAN_COAT  = Color("2f3a2a")
const HUMAN_SKIN  = Color("c98f63")
const UI_TEXT     = Color("f2f7fb")
const UI_DIM      = Color("93a2b4")
const UI_PANEL    = Color(0.05, 0.07, 0.11, 0.78)
const UI_GOOD     = Color("6fd08a")
const UI_WARN     = Color("e8b93a")
