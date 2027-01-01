extends RefCounted
## The one place for how the interface looks: colours, fonts, plates, icons, item pictures, the theme and the
## small widgets. To restyle the game, change this file. The style is "Quarantine signs": worn road-sign paint,
## stencil lettering, square edges, no glows (docs/design/ui-styles/, style 1). Sizes are the game's own pixels
## at 1600x720.

const INK := Color("#171411")
const BONE := Color("#d3ccba")
const TEXT := Color("#d9d2c0")
const DIM := Color("#aaa294")
const YELLOW := Color("#c59b34")
const RED := Color("#97282b")
const HOT := Color("#ff8a86")
const HEALTH := Color("#c1262d")  # the health bar is this red all through, at every level
# What a thing is about, in the same worn sign paint as the rest. Every screen, the HUD and the map take these.
const FOOD := Color("#d29a42")
const WATER := Color("#6f9dba")
const REST := Color("#a391b5")
const GOOD := Color("#93ad6a")
const ORANGE := Color("#c9702f")
const PURPLE := Color("#7d5a9e")
const PAN := Color("#3b3c3b")  # a steel plate
const LINE := Color("#77736a")
const SURFACE := Color("#3b3c3b")
const SURFACE_HI := Color("#55544e")
const SLOT := Color("#191817")
const GLASS := Color(0.098, 0.094, 0.09, 0.94)  # a black plate over the picture or the game
const SHADE := Color(0.07, 0.067, 0.058, 0.62)  # dims what is behind a screen
const SCREEN := Color(0.23, 0.235, 0.23, 1.0)
const DEATH := Color(0.2, 0.02, 0.025, 0.72)
const MAPS := {"suburb": ["Villa Sampaguita", "Suburb, 6 km"], "city": ["Bayanihan Bay", "City, 8 km"],
	"ulap": ["Hagdang Ulap", "Mountains, 8 km"], "playtest": ["Playtest", "Test ground, 128 m"]}
const CREDIT := "© OpenStreetMap contributors"
const CREDIT_MAPS := ["suburb", "city", "ulap"]  # the maps made from OpenStreetMap data
## Each paint's own colour, laid thinly inside a framed plate: the dirt stays, but does not fight the words on it.
const WASH := {"white": Color(0.77, 0.74, 0.66, 0.6), "yellow": Color(0.69, 0.54, 0.17, 0.6), "red": Color(0.52, 0.15, 0.16, 0.5),
	"green": Color(0.25, 0.33, 0.22, 0.5), "steel": Color(0.18, 0.175, 0.165, 0.5), "black": Color(0.1, 0.095, 0.09, 0.5)}

## 24 px line icons, for the signs that have no solid drawing in STENCILS.
const ICONS := {
	"bag": "M6 9a6 6 0 0 1 12 0v11H6zM9 5V3h6v2M6 14h12M10 14v3h4v-3", "chat": "M4 5h16v11H10l-5 4v-4H4z", "pause": "M8 5v14M16 5v14", "menu": "M4 7h16M4 12h16M4 17h16",
	"run": "M15 3.5a1.8 1.8 0 1 0 .1 0M13 8l-4 5 4 3v5M13 8l3 4h4M9 13l-2 4H3M13 8L8 7 6 10",
	"reload": "M19 8a8 8 0 1 0 1 5M20 3v5h-5", "door": "M6 21V3h12v18M3 21h18M14.5 12v.5", "water": "M12 3c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11z",
	"food": "M7 3v7a2 2 0 0 0 4 0V3M9 3v18M17 21v-7h-3c0-6 1-10 3-11z", "moon": "M19 14A8 8 0 1 1 10 4a7 7 0 0 0 9 10z",
	"heart": "M12 20C5 15 3 12 3 8.5a4.5 4.5 0 0 1 9-1 4.5 4.5 0 0 1 9 1c0 3.5-2 6.5-9 11.5z",
	"blood": "M12 3c4 5 6 8 6 11a6 6 0 0 1-12 0c0-3 2-6 6-11zM9 15a3 3 0 0 0 3 3",
	"sun": "M12 8a4 4 0 1 0 .1 0M12 2v2M12 20v2M2 12h2M20 12h2M5 5l1.5 1.5M17.5 17.5L19 19M19 5l-1.5 1.5M6.5 17.5L5 19",
	"cloud": "M7 18a4 4 0 0 1 0-8 5.5 5.5 0 0 1 10.5 1.5A3.3 3.3 0 0 1 17 18z", "rain": "M7 14a4 4 0 0 1 0-8 5.5 5.5 0 0 1 10.5 1.5A3.3 3.3 0 0 1 17 14zM8 17l-1 3M13 17l-1 3M18 17l-1 3",
	"storm": "M7 14a4 4 0 0 1 0-8 5.5 5.5 0 0 1 10.5 1.5A3.3 3.3 0 0 1 17 14zM12 14l-3 5h4l-2 4",
	"gear": "M12 9a3 3 0 1 0 .1 0M12 2v4M12 18v4M2 12h4M18 12h4M5 5l3 3M16 16l3 3M19 5l-3 3M8 16l-3 3", "user": "M12 4a4 4 0 1 0 .1 0M4 21c0-5 3-7 8-7s8 2 8 7", "play": "M7 4l12 8-12 8z",
	"people": "M8 5a3.5 3.5 0 1 0 .1 0M2 20c0-4 2-6 6-6s6 2 6 6M17 7a2.5 2.5 0 1 0 .1 0M16 14c4 0 6 2 6 5", "back": "M15 4l-8 8 8 8", "next": "M9 4l8 8-8 8", "x": "M5 5l14 14M19 5L5 19",
	"lock": "M6 11h12v10H6zM8 11V7a4 4 0 0 1 8 0v4", "horn": "M4 10v4h4l7 5V5L8 10zM18 9a4 4 0 0 1 0 6", "light": "M10 5c-8 0-8 14 0 14zM14 7h7M14 12h7M14 17h7",
	"exit": "M14 4H5v16h9M10 12h11M17 8l4 4-4 4", "fuel": "M5 21V4h9v17M4 21h11M7 8h5M14 10h3v7a1.5 1.5 0 0 0 3 0V8l-3-3",
	"craft": "M14 5l5 5-3 3-5-5zM12.5 9.5L4 18l2 2 8.5-8.5M14 5l-3-2", "skill": "M5 20v-6M12 20V9M19 20V4", "hp": "M9 3h6v6h6v6h-6v6H9v-6H3V9h6z",
	"sound": "M4 10v4h4l6 5V5L8 10zM18 8a6 6 0 0 1 0 8", "screen": "M3 5h18v12H3zM8 21h8",
	"pad": "M7 8h10a5 5 0 0 1 0 10c-2 0-2-2-5-2s-3 2-5 2A5 5 0 0 1 7 8zM8 11v4M6 13h4M16 12v.1M18 14v.1",
	"drop": "M12 4v12M7 11l5 5 5-5M5 20h14", "bed": "M3 19V6M3 15h18v4M21 15v-3a3 3 0 0 0-3-3H9v6M6 11v.1",
	"hand": "M8 13V5a1.5 1.5 0 0 1 3 0v6V4a1.5 1.5 0 0 1 3 0v7V6a1.5 1.5 0 0 1 3 0v9c0 4-2 6-6 6-3 0-4-2-7-7 0-2 2-2 4 1z",
	"fist": "M6 11V8a2 2 0 0 1 4 0V6a2 2 0 0 1 4 0v1a2 2 0 0 1 4 0v7c0 4-3 6-6 6s-6-2-6-6zM10 8v4M14 7v5M6 12h6",
}

## Solid drawings on a 64 px square: f is filled, k is a thick limb, l is cut out of them like a stencil's bridges.
const STENCILS := {
	"bag": {"f": "M16 26C16 10 48 10 48 26V57H16Z M8 36H13V55H8Z M51 36H56V55H51Z M25 12V4H39V12H34V9H30V12Z", "l": "M16 33H48 M25 43H39V52H25Z"},
	"chat": {"f": "M5 9H59V45H33L18 58V45H5Z", "l": "M15 22H49 M15 33H38"},
	"pause": {"f": "M14 9H27V55H14Z M37 9H50V55H37Z"},
	"menu": {"f": "M9 13H55V21H9Z M9 28H55V36H9Z M9 43H55V51H9Z"},
	"run": {"f": "M47 10A6.5 6.5 0 1 1 34 10A6.5 6.5 0 1 1 47 10Z", "k": "M34 22L27 38L39 45L35 59 M27 38L22 49L9 50 M34 22L44 31L54 26 M34 22L22 23L16 33"},
	"sneak": {"f": "M51 17A8 8 0 1 1 35 17A8 8 0 1 1 51 17Z", "k": "M32 27L14 43 M14 43L42 40L30 56H43 M32 27L45 33L57 29"},
	"reload": {"f": "M44 4L60 21L39 27Z", "k": "M52 34A20 20 0 1 1 44 16"},
	"door": {"f": "M14 5H50V59H14Z", "l": "M22 14H42V28H22Z M42 36V43"},
	"water": {"f": "M32 5C43 20 51 30 51 41A19 19 0 0 1 13 41C13 30 21 20 32 5Z", "l": "M22 41A10 10 0 0 0 32 51"},
	"blood": {"f": "M24 4C32 16 39 24 39 33A15 15 0 0 1 9 33C9 24 16 16 24 4Z M48 32C53 40 57 44 57 50A8.5 8.5 0 0 1 40 50C40 44 43 40 48 32Z"},
	"sun": {"f": "M45 32A13 13 0 1 1 19 32A13 13 0 1 1 45 32Z", "k": "M32 4V11 M32 53V60 M4 32H11 M53 32H60 M12 12L17 17 M47 47L52 52 M52 12L47 17 M17 47L12 52"},
	"back": {"f": "M41 6L15 32L41 58L50 49L33 32L50 15Z"},
	"x": {"k": "M14 14L50 50 M50 14L14 50"},
	"hp": {"f": "M23 7H41V23H57V41H41V57H23V41H7V23H23Z"},
	"skill": {"f": "M8 40H20V57H8Z M26 25H38V57H26Z M44 8H56V57H44Z"},
	"pistol": {"f": "M5 16H57V29H38C38 37 34 39 28 39L25 56H9L14 31H5Z", "l": "M6 23H56 M29 30V38H36 M46 17V22"},
	"bat": {"f": "M10 57L6 53L36 19C44 9 53 4 58 7C62 12 55 21 46 28Z", "l": "M15 42L21 48 M19 38L25 44"},
	"ammo": {"f": "M10 56V28C10 20 13 14 16 11C19 14 22 20 22 28V56Z M26 56V28C26 20 29 14 32 11C35 14 38 20 38 28V56Z M42 56V28C42 20 45 14 48 11C51 14 54 20 54 28V56Z", "l": "M10 30H22 M26 30H38 M42 30H54"},
	"tin": {"f": "M15 12C15 7 49 7 49 12V54C49 59 15 59 15 54Z", "l": "M15 19H49 M15 47H49 M25 36C24 28 34 26 39 32C42 38 35 39 32 36C30 40 26 40 25 36Z"},
	"bottle": {"f": "M26 5H38V13C38 18 46 20 46 28V58H18V28C18 20 26 18 26 13Z", "l": "M26 13H38 M18 33H46 M18 45H46"},
	"band": {"f": "M28 12C41 12 49 21 49 33C49 38 48 42 46 45H59V55H28C15 55 7 46 7 33C7 21 15 12 28 12Z", "l": "M36 33A8 8 0 1 1 20 33A8 8 0 1 1 36 33 M28 45H46"},
	"torso": {"f": "M22 9L32 15L42 9L58 20L51 37L45 34V58H19V34L13 37L6 20Z", "l": "M32 15V58 M24 44H28 M36 44H40"},
	"plank": {"f": "M4 44L46 7L60 18L18 56Z", "l": "M12 45L50 12 M20 50L55 19"},
	"nails": {"f": "M8 10H24V16H19V47L16 57L13 47V16H8Z M29 15H43V21H39V46L36 55L33 46V21H29Z M46 9H60V15H56V42L53 51L50 42V15H46Z"},
	"pick": {"k": "M8 22H46L54 14 M8 42H52V52"},
	"hammer": {"f": "M9 9H42L54 16V26H38V58H26V26H9Z", "l": "M26 26H38 M17 9V26"},
	"can": {"f": "M20 6H44L47 12V53L44 59H20L17 53V12Z", "l": "M17 14H47 M18 40L46 24 M18 50L46 34"},
	"box": {"f": "M12 8H52V57H12Z", "l": "M12 20H52 M42 38A10 10 0 1 1 22 38A10 10 0 1 1 42 38 M29 36V40 M35 36V40"},
	"ration": {"f": "M10 40C10 26 20 18 34 18S54 27 54 38S44 54 30 54S10 52 10 40Z", "l": "M21 30L29 38 M34 27L43 36"},
	"pills": {"f": "M16 22H48V58H16Z M19 7H45V18H19Z", "l": "M32 30V50 M22 40H42"},
	"aid": {"f": "M6 18H22V8H42V18H58V56H6Z", "l": "M28 14H36 M32 25V49 M20 37H44"},
	"cloth": {"f": "M7 19L32 8L57 19V45L32 56L7 45Z", "l": "M7 19L32 31L57 19 M32 31V56"},
	"matches": {"f": "M10 30H54V56H10Z M18 8H24V26H18Z M29 5H35V26H29Z M40 8H46V26H40Z", "l": "M10 38H54"},
	"jerry": {"f": "M14 16H20V6H38V16L52 28V58H14Z", "l": "M24 11H34 M22 30L44 50 M44 30L22 50"},
	"seed": {"f": "M16 8H48V58H16Z", "l": "M16 17H48 M32 26C45 34 40 50 32 50S19 34 32 26Z"},
	"bar": {"k": "M14 56L42 20C46 10 56 10 56 20"},
	"shovel": {"k": "M10 56L36 28", "f": "M34 16L48 6L60 18L50 32L38 34L32 28Z"},
	"blade": {"f": "M20 40L50 8L58 4L56 14L30 46Z M10 38L16 34L32 50L28 56Z", "k": "M18 48L8 58"},
	"cleaver": {"f": "M24 6H52V42H24Z M27 42H37V60H27Z", "l": "M46 12V14 M24 42H52"},
	"long": {"f": "M3 42L17 29H31L58 18L61 25L33 39H27L21 35L13 52H3Z", "l": "M31 29L58 20"},
	"axe": {"k": "M14 56L44 16", "f": "M34 10L46 6C58 10 62 22 58 34L48 26L40 24Z"},
	"pipe": {"k": "M12 54L50 12", "f": "M42 6L48 2L62 15L57 21Z"},
	"legs": {"f": "M17 7H47L52 57H37L32 27L27 57H12Z", "l": "M16 16H48"},
	"feet": {"f": "M16 7H38V33L58 42V57H16Z", "l": "M16 49H58"},
	"head": {"f": "M10 40C10 8 54 8 54 40Z M6 43H58V53H6Z"},
	"belt": {"f": "M4 26H60V40H4Z", "l": "M24 22H40V44H24Z M32 33H40"},
	"pack": {"f": "M16 20C16 10 48 10 48 20L52 56H12Z", "k": "M24 14C24 2 40 2 40 14", "l": "M20 36H44V50H20Z"},
	"key": {"k": "M26 32H57 M47 32V46 M56 32V42", "f": "M30 32A13 13 0 1 1 4 32A13 13 0 1 1 30 32Z", "l": "M20 32A3 3 0 1 1 14 32A3 3 0 1 1 20 32"},
	"fish": {"f": "M6 32C16 15 36 15 47 28L59 17V47L47 36C36 49 16 49 6 32Z", "l": "M22 22C27 28 27 36 22 42 M13 30H16"},
	"coil": {"f": "M54 32A22 22 0 1 1 10 32A22 22 0 1 1 54 32Z M41 32A9 9 0 1 0 23 32A9 9 0 1 0 41 32Z", "k": "M46 47L57 58", "l": "M48 32A16 16 0 1 1 16 32A16 16 0 1 1 48 32"},
	"saw": {"f": "M4 40L44 20L48 28L44 30L45 37L38 34L37 42L30 38L29 46L22 42L21 50L14 46L12 52Z M43 16L58 10L62 30L50 36Z", "l": "M51 20L54 27"},
	"heavy_pistol": {"f": "M3 14H60V31H40L37 40H29L27 58H9L14 33H3Z", "l": "M6 23H57 M29 33V37H35"},
	"compact_pistol": {"f": "M14 18H50V32H37C37 39 34 41 29 41L27 54H14L18 32H14Z", "l": "M16 25H47"},
	"compact_smg": {"f": "M8 18H50V25H60V31H50V36H36V60H27V36H25L21 48H12L16 36H8Z", "l": "M27 46H36 M12 27H46"},
	"tactical_smg": {"f": "M2 20H12V24H48V19H56V24H62V31H52V34H40L46 55L37 58L31 34H27L23 49H15L18 34H12V41H2Z", "l": "M16 29H46 M4 28H10"},
	"vintage_smg": {"f": "M2 40L18 24H62V30H44V34C52 36 52 52 40 52C28 52 28 36 34 33H24L16 44Z", "l": "M43 43A3 3 0 1 1 37 43A3 3 0 1 1 43 43 M46 27H52 M55 27H59"},
	"assault_rifle": {"f": "M2 30L18 24V20H46V25H58V19H61V30H46V34H40C42 45 47 52 55 55L48 61C38 54 33 45 32 34H27L24 47H16L19 33L2 43Z", "l": "M20 28H44"},
	"compact_rifle": {"f": "M4 22H12V26H18V20H46V23H56V20H62V34H56V31H46V35H40L46 55L37 58L31 35H28L25 48H17L20 35H12V41H4Z", "l": "M8 30V37 M20 27H43"},
	"military_rifle": {"f": "M2 24H18V20H22V12H44V20H48V25H58V22H62V33H48V35H41L43 55H33L31 35H27L24 48H17L19 35L2 39Z", "l": "M26 16H40 M22 27H45"},
	"improvised_rifle": {"f": "M2 34L18 26H34V22H60V29H46V36H42V54H31V36H26L24 49H16L18 36L4 45Z", "l": "M38 22L44 36 M24 26L30 36 M34 46H42"},
	"marksman_rifle": {"f": "M2 30H20V26H24V22H20V14H46V22H38V26H48V29H62V33H48V35H38V44H30V35H25L23 46H16L17 37L2 42Z", "l": "M24 18H42"},
	"bolt_rifle": {"f": "M2 40L18 29H34V25H56V22H62V34H56V32H46L32 37H25L23 44L18 44L18 40L6 51H2Z M30 36L38 48L33 51L27 39Z", "l": "M36 29H52"},
	"double_shotgun": {"f": "M2 42L18 27H62V32H30V35H62V40H34L30 38H25L18 38L9 54H2Z", "l": "M30 33H60"},
	"pump_shotgun": {"f": "M2 28H18V25H60V30H56V33H58V42H40V33H30L27 35L22 50H14L18 35H10V40H2Z", "l": "M44 33V42 M49 33V42 M54 33V42"},
	"light_mg": {"f": "M2 22H16V19H26L30 10H40L44 19H46V24H62V30H52L58 52H52L48 34L44 52H38L43 30H38V48H22V34H18L16 44H10L12 34L2 40Z", "l": "M33 14H37 M22 40H38"},
	"improvised_mg": {"f": "M4 20H30V18H62V25H30V28H62V35H38V38H34A10 10 0 1 1 20 40V36H18L16 52H8L10 30H4Z", "l": "M24 44H32 M46 18V35 M20 24H28"},
	"crossbow": {"f": "M4 34L16 28H56V35H30L28 38H23L20 46H14L16 38L8 46Z M44 6C58 16 58 48 44 58L42 52C51 44 51 20 42 12Z", "l": "M18 31H52"},
	"flare_gun": {"f": "M12 14H56V34H38C38 41 34 43 29 43L27 58H11L17 34H12Z", "l": "M48 14V34 M16 24H42"},
	"bolt": {"f": "M6 50L44 12L42 8L56 8V22L52 20L14 58L12 52Z M4 42L14 44L10 52Z M14 60L20 50L24 54Z", "l": "M40 18L46 24"},
	"flare": {"f": "M20 8H44V58H20Z", "l": "M20 18H44 M20 46H44 M32 24V40"},
}
const PICTURE_OF := {"heavy_pistol": "heavy_pistol", "compact_pistol": "compact_pistol", "compact_smg": "compact_smg", "tactical_smg": "tactical_smg", "vintage_smg": "vintage_smg", "assault_rifle": "assault_rifle", "compact_rifle": "compact_rifle", "military_rifle": "military_rifle", "improvised_rifle": "improvised_rifle", "marksman_rifle": "marksman_rifle", "bolt_rifle": "bolt_rifle", "double_shotgun": "double_shotgun", "pump_shotgun": "pump_shotgun", "light_mg": "light_mg", "improvised_mg": "improvised_mg", "crossbow": "crossbow", "flare_gun": "flare_gun", "bolt": "bolt", "flare": "flare", "canned_beans": "tin", "warm_beans": "tin", "crackers": "box", "soda": "can", "water_bottle_empty": "bottle", "bandage": "band", "splint": "plank",
	"antibiotics": "pills", "rehydration_salts": "pills", "first_aid_kit": "aid", "repair_kit": "aid", "cloth": "cloth", "plank": "plank",
	"nails": "nails", "hammer": "hammer", "lockpick": "pick", "matches": "matches", "pipe": "pipe", "bat": "bat", "crowbar": "bar", "shovel": "shovel", "axe": "axe",
	"knife": "blade", "machete": "blade", "sword": "blade", "pistol": "pistol", "rifle": "long", "shotgun": "long",
	"balisong": "blade", "bolo": "cleaver", "kampilan": "blade", "sibat": "long", "sumpit": "long", "paltik": "pistol", "stone": "box",
	"sling_bag": "pack", "school_backpack": "pack", "hiking_pack": "pack",
	"canned_sardines": "tin", "canned_meat": "tin", "instant_noodles": "box", "chocolate_bar": "box", "juice_box": "box", "energy_drink": "can",
	"raw_fish": "fish", "cooked_fish": "fish", "trauma_kit": "aid", "duct_tape": "coil", "rope": "coil", "wire": "coil", "scrap_metal": "plank",
	"saw": "saw", "screwdriver": "pick", "revolver": "pistol", "carbine": "long", "sawed_off": "long", "hatchet": "axe", "frying_pan": "hammer",
	"golf_club": "bat", "sledgehammer": "hammer", "nightstick": "pipe", "pitchfork": "long", "duffel_bag": "pack"}
const PICTURE_BY_TYPE := {"food": "ration", "drink": "bottle", "medical": "pills", "material": "cloth", "tool": "hammer", "fuel": "jerry",
	"seed": "seed", "ammo": "ammo", "kit": "kit", "key": "key", "melee": "pipe", "firearm": "pistol"}

static var _cache := {}
static var _theme: Theme
static var _fonts := {}


static func font(bold := false) -> Font:
	if not _fonts.has(bold):
		var f := FontVariation.new()
		f.base_font = load("res://assets/ui/%s.ttf" % ("BigShouldersStencil" if bold else "Overpass"))
		var server := TextServerManager.get_primary_interface()
		f.variation_opentype = {server.name_to_tag("wght"): 800 if bold else 700}
		_fonts[bold] = f
	return _fonts[bold]


static func texture(paint: String) -> Texture2D:
	if not _cache.has(paint):  # held here: a plate drawn once and dropped must not free its sheet
		_cache[paint] = load("res://assets/ui/sign/%s.webp" % paint)
	return _cache[paint]


static func _raster(body: String, box_size: int, px: int) -> Image:
	var img := Image.new()
	img.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">%s</svg>' % [box_size, box_size, box_size, box_size, body], float(px) / box_size)
	img.convert(Image.FORMAT_RGBA8)
	return img


## Holes where the sprayed paint has flaked off.
static func _flake(img: Image) -> void:
	var mask := texture("flake").get_image()
	if mask.is_compressed():
		mask.decompress()
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a > 0.0:
				c.a *= mask.get_pixel((x * 3 + 130) % mask.get_width(), (y * 3 + 70) % mask.get_height()).a
				img.set_pixel(x, y, c)


## A white picture of one of STENCILS, to be tinted by whoever draws it.
static func _stencil(id: String, px: int) -> Texture2D:
	var key := "stencil:%s:%d" % [id, px]
	if not _cache.has(key):
		var d: Dictionary = STENCILS[id]
		var body := '<path d="%s" fill="#ffffff"/>' % d.get("f", "")
		if d.has("k"):
			body += '<path d="%s" fill="none" stroke="#ffffff" stroke-width="7.5"/>' % d["k"]
		var img := _raster(body, 64, px)
		if d.has("l"):
			var cuts := _raster('<path d="%s" fill="none" stroke="#000000" stroke-width="4"/>' % d["l"], 64, px)
			for y in img.get_height():
				for x in img.get_width():
					var c := img.get_pixel(x, y)
					c.a *= 1.0 - cuts.get_pixel(x, y).a
					img.set_pixel(x, y, c)
		if px >= 56:
			_flake(img)
		_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


## A white icon, to be tinted by whoever draws it.
static func icon(icon_name: String, px := 44) -> Texture2D:
	if STENCILS.has(icon_name):
		return _stencil(icon_name, px)
	var key := "%s:%d" % [icon_name, px]
	if not _cache.has(key):
		_cache[key] = ImageTexture.create_from_image(_raster('<path d="%s" fill="none" stroke="#ffffff" stroke-width="2.6" stroke-linecap="square" stroke-linejoin="miter"/>' % ICONS.get(icon_name, ""), 24, px))
	return _cache[key]


## A white stencil of an item. Placeable kits look alike, so their colour is painted on by `item_tint`.
static func item_icon(id: String, px := 72) -> Texture2D:
	var info: Dictionary = ItemDB.info(id)
	var pic: String = PICTURE_OF.get(id, "")
	if pic == "":
		pic = str(info.get("slot", "")) if info.get("type", "") == "clothing" else str(PICTURE_BY_TYPE.get(info.get("type", ""), "box"))
	return _stencil(pic if STENCILS.has(pic) else "box", px)


static func item_tint(id: String, ink := BONE) -> Color:
	var info: Dictionary = ItemDB.info(id)
	if info.get("type", "") == "kit" and ink != INK:
		return Color(info.get("color", "#d3ccba")).lightened(0.3)
	return ink


static func box(color: Color, _radius := 0, pad := 0, border := 0, border_color := Color.TRANSPARENT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_content_margin_all(pad)
	s.set_border_width_all(border)
	s.border_color = border_color
	return s


## A painted metal plate: paint is "yellow", "white", "red", "green", "steel" or "black"; line is the painted
## frame inside its edge; shape is "", "octagon" or "diamond".
static func plate(paint: String, line := Color.TRANSPARENT, pad := 16, shadow := true, shape := "") -> Plate:
	var s := Plate.new()
	s.tex = texture(paint)
	s.line = line
	s.shadow = shadow
	s.shape = shape
	s.paint = paint
	s.seed_at = hash([paint, line, pad, shadow, shape]) % 997
	s.set_content_margin_all(pad)
	s.content_margin_top = minf(pad, 10.0)  # stencil letters are tall already
	s.content_margin_bottom = minf(pad, 10.0)
	return s


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	_theme = t
	t.default_font = font()
	t.default_font_size = 26
	t.set_color("font_color", "Label", TEXT)
	_button_styles(t, "Button", ["white", INK, INK], ["yellow", INK, INK])
	t.set_type_variation("Primary", "Button")
	_button_styles(t, "Primary", ["yellow", INK, INK], ["white", INK, INK])
	t.set_type_variation("Glass", "Button")
	_button_styles(t, "Glass", ["steel", BONE, BONE], ["yellow", INK, INK])
	t.set_type_variation("Flat", "Button")
	_button_styles(t, "Flat", ["black", Color.TRANSPARENT, BONE], ["yellow", INK, INK])
	t.set_stylebox("normal", "LineEdit", box(INK, 0, 20, 3, LINE))
	t.set_stylebox("focus", "LineEdit", box(Color.TRANSPARENT, 0, 20, 4, YELLOW))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", DIM)
	t.set_stylebox("panel", "PanelContainer", plate("steel", BONE, 20))
	for style in [["slider", INK], ["grabber_area", BONE], ["grabber_area_highlight", BONE]]:
		var bar := box(style[1], 0, 0, 3 if style[0] == "slider" else 0, BONE)
		bar.content_margin_top = 7
		bar.content_margin_bottom = 7
		t.set_stylebox(style[0], "HSlider", bar)
	var knob := texture("yellow").get_image()
	if knob.is_compressed():
		knob.decompress()
	knob = knob.get_region(Rect2i(200, 120, 34, 56))
	knob.convert(Image.FORMAT_RGBA8)
	for r in [Rect2i(6, 6, 22, 4), Rect2i(6, 46, 22, 4), Rect2i(6, 6, 4, 44), Rect2i(24, 6, 4, 44)]:
		knob.fill_rect(r, INK)
	for n in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(n, "HSlider", ImageTexture.create_from_image(knob))
	t.set_stylebox("background", "ProgressBar", bar_back())
	t.set_stylebox("fill", "ProgressBar", box(BONE))
	for n in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(n, "VScrollBar", box(Color(BONE, 0.5), 0, 13))  # 26 px wide: a finger can take it
	t.set_stylebox("scroll", "VScrollBar", box(Color(INK, 0.4), 0, 13))
	return t


## The black frame a bar's fill sits in.
static func bar_back() -> StyleBoxFlat:
	var s := box(INK)
	s.set_expand_margin_all(3)
	return s


## rest and down: [paint, frame line, lettering] at rest and when pressed.
static func _button_styles(t: Theme, type: String, rest: Array, down: Array) -> void:
	var normal := plate(rest[0], rest[1])
	var pressed := plate(down[0], down[1])
	t.set_stylebox("normal", type, normal)
	t.set_stylebox("hover", type, normal)
	t.set_stylebox("pressed", type, pressed)
	t.set_stylebox("hover_pressed", type, pressed)
	t.set_stylebox("disabled", type, plate("black", LINE, 16, false))
	t.set_stylebox("focus", type, box(Color.TRANSPARENT, 0, 0, 4, HOT))
	t.set_font("font", type, font(true))
	for n in ["font_color", "font_focus_color", "font_hover_color", "icon_normal_color", "icon_focus_color", "icon_hover_color"]:
		t.set_color(n, type, rest[2])
	for n in ["font_pressed_color", "font_hover_pressed_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		t.set_color(n, type, down[2])
	t.set_color("font_disabled_color", type, Color(BONE, 0.4))
	t.set_color("icon_disabled_color", type, Color(BONE, 0.4))
	t.set_constant("h_separation", type, 14)


## Large and bold words are stencilled; small print is set in the road-sign face.
static func label(text: String, size := 28, color := TEXT, bold := false) -> Label:
	var l := Label.new()
	l.text = text
	var stencil := bold or size >= 30
	l.add_theme_font_override("font", font(stencil))
	l.add_theme_font_size_override("font_size", roundi(size * (1.15 if stencil else 0.88)))
	l.add_theme_color_override("font_color", color)
	return l


static func wrapped(text: String, size := 26, color := DIM) -> Label:
	var l := label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## kind: "" (white sign), "Primary" (yellow), "Glass" (steel) or "Flat" (black, unframed).
static func button(text: String, w := 0.0, h := 84.0, kind := "", icon_name := "", size := 32) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, h)
	b.theme_type_variation = kind
	b.add_theme_font_size_override("font_size", roundi(size * 1.15))
	if icon_name != "":
		b.icon = icon(icon_name, 44)
		if text == "":
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return b


## A plate that holds things: black for GLASS, steel otherwise, or the paint named.
static func card(color := PAN, pad := 16, paint := "") -> PanelContainer:
	var p := PanelContainer.new()
	if paint == "":
		paint = "black" if color == GLASS else "steel"
	var line := INK if paint in ["yellow", "white"] else BONE
	p.add_theme_stylebox_override("panel", plate(paint, line, pad))
	return p


static func shade(color := SHADE) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return r


## A whole screen of worn steel.
static func steel() -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", plate("steel", Color.TRANSPARENT, 0, false))
	p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var veil := shade(Color(INK, 0.3))  # keeps words readable over the rust
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(veil)
	return p


## Hazard tape, painted up to `share` of its width.
static func tape(h := 22.0) -> Tape:
	var t := Tape.new()
	t.custom_minimum_size = Vector2(0, h)
	return t


## The steel pole a sign stands on.
static func post(at: Rect2) -> Control:
	var p := Control.new()
	p.position = at.position
	p.size = at.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.draw.connect(func():
		for band in [[0.0, 1.0, "#24231f"], [0.18, 0.12, "#74736c"], [0.3, 0.44, "#4c4b46"]]:
			p.draw_rect(Rect2(p.size.x * band[0], 0, p.size.x * band[1], p.size.y), Color(band[2])))
	return p


static func icon_rect(tex: Texture2D, color := Color.WHITE) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.modulate = color
	r.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


static func hbox(gap := 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	return h


static func vbox(gap := 12) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", gap)
	return v


## A weight in whole numbers, never a decimal: "2 kg", else in grams.
@warning_ignore("integer_division")
static func weight_text(kg: float) -> String:
	var g := roundi(kg * 1000.0)
	return "%d kg" % (g / 1000) if g > 0 and g % 1000 == 0 else "%d g" % g


## A square of the bag grid. id "" is an empty place; share (0..1) draws the wear bar.
static func slot(id: String, count := 0, share := -1.0, selected := false, side := 112.0) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(side, side)
	b.focus_mode = Control.FOCUS_NONE
	var normal: StyleBox = plate("yellow", INK, 0) if selected \
		else box(Color(INK, 0.55), 0, 0, 3, Color(BONE, 0.62 if id != "" else 0.28))
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(state, normal)
	if id == "":
		b.disabled = true
		return b
	var ink := INK if selected else BONE
	b.tooltip_text = ItemDB.item_name(id)
	var pic := icon_rect(item_icon(id, int(side * 0.64)), item_tint(id, ink))
	pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(pic)
	if count > 1:
		var n := label(str(count), 25, ink, true)
		n.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 10)
		n.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		n.grow_vertical = Control.GROW_DIRECTION_BEGIN
		b.add_child(n)
	if share >= 0.0:
		var r := ColorRect.new()
		r.color = ink
		r.position = Vector2(12, side - 16)
		r.size = Vector2((side - 24.0) * share, 6)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(r)
	return b


## Back sign and screen title, top left.
static func title_bar(text: String, back: Callable) -> HBoxContainer:
	var h := hbox(16)
	h.position = Vector2(48, 32)
	var b := button("", 96, 96, "", "back")
	b.pressed.connect(back)
	h.add_child(b)
	var sign_card := card(PAN, 30, "yellow")
	sign_card.custom_minimum_size = Vector2(0, 96)
	var words := label(text, 48, INK, true)
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sign_card.add_child(words)
	var style: StyleBox = sign_card.get_theme_stylebox("panel")
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	h.add_child(sign_card)
	return h


## One choice out of a row of buttons.
class Segmented extends HBoxContainer:
	signal picked(i: int)

	var selected := 0:
		set(v):
			selected = v
			for i in get_child_count():
				(get_child(i) as Button).set_pressed_no_signal(i == v)

	func setup(options: Array, at: int, h := 88.0) -> void:
		add_theme_constant_override("separation", 0)
		for i in options.size():
			var b := Button.new()
			b.text = str(options[i])
			b.theme_type_variation = "Glass"
			b.toggle_mode = true
			b.custom_minimum_size = Vector2(0, h)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.pressed.connect(func():
				selected = i
				picked.emit(i))
			add_child(b)
		selected = at


## An on/off switch: a small sign that slides.
class Switch extends Button:
	const Look := preload("res://scripts/ui.gd")

	var _on_plate: StyleBox = Look.plate("yellow", Color.TRANSPARENT, 0, false)
	var _off_plate: StyleBox = Look.plate("white", Color.TRANSPARENT, 0, false)

	func _init(on := false) -> void:
		toggle_mode = true
		button_pressed = on
		custom_minimum_size = Vector2(112, 56)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())
		toggled.connect(func(_on): queue_redraw())

	func _draw() -> void:
		draw_rect(Rect2(0, 0, 112, 56), Look.INK)
		var knob := Rect2(52 if button_pressed else 6, 6, 54, 44)
		draw_style_box(_on_plate if button_pressed else _off_plate, knob)
		var f: Font = Look.font(true)
		draw_string(f, knob.position + Vector2(0, 33), "ON" if button_pressed else "OFF", HORIZONTAL_ALIGNMENT_CENTER, 54, 28, Look.INK)


## A tick box with its words beside it, and a hint under them; the whole row takes the tap.
class Check extends Button:
	const Look := preload("res://scripts/ui.gd")

	var words := ""
	var hint := ""

	func _init(text_: String, hint_ := "") -> void:
		words = text_
		hint = hint_
		toggle_mode = true
		custom_minimum_size = Vector2(0, 60)
		for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			add_theme_stylebox_override(state, StyleBoxEmpty.new())
		toggled.connect(func(_on): queue_redraw())

	func _draw() -> void:
		var top := (size.y - 48.0) / 2.0
		draw_rect(Rect2(0, top, 48, 48), Look.INK)
		draw_rect(Rect2(2, top + 2, 44, 44), Look.BONE, false, 4.0)
		if button_pressed:
			draw_polyline(PackedVector2Array([Vector2(10, top + 25), Vector2(20, top + 35), Vector2(38, top + 13)]), Look.YELLOW, 7.0)
		var ink := Color(Look.TEXT, 0.5 if disabled else 1.0)
		var line := size.y / 2.0 + (10.0 if hint == "" else -2.0)
		draw_string(Look.font(), Vector2(66, line), words, HORIZONTAL_ALIGNMENT_LEFT, size.x - 66, 26, ink)
		if hint != "":
			draw_string(Look.font(), Vector2(66, line + 24), hint, HORIZONTAL_ALIGNMENT_LEFT, size.x - 66, 18, Color(Look.DIM, ink.a))


## A plate of painted metal with worn edges, drawn from one of the textures in assets/ui/sign.
class Plate extends StyleBox:
	var tex: Texture2D
	var paint := ""
	var line := Color.TRANSPARENT
	var shadow := true
	var shape := ""
	var seed_at := 0

	func _points(r: Rect2) -> PackedVector2Array:
		var unit: Array = [[0, 0], [1, 0], [1, 1], [0, 1]]
		if shape == "octagon":
			unit = [[0.29, 0], [0.71, 0], [1, 0.29], [1, 0.71], [0.71, 1], [0.29, 1], [0, 0.71], [0, 0.29]]
		elif shape == "diamond":
			unit = [[0.5, 0], [1, 0.5], [0.5, 1], [0, 0.5]]
		var out := PackedVector2Array()
		for u in unit:
			out.append(r.position + r.size * Vector2(u[0], u[1]))
		return out

	func _draw(item: RID, rect: Rect2) -> void:
		var size := tex.get_size()
		# every kind of plate is cut from a different part of the sheet; one made again on a refresh keeps its dirt
		# The place depends on the plate alone, not on its size: a plate that grows keeps its dirt where it was.
		var from := Vector2(seed_at * 113, seed_at * 71).posmodv((size * 0.5).max(Vector2.ONE))
		var points := _points(rect)
		if shadow:
			var cast := Transform2D(0.0, Vector2(5, 7)) * points
			RenderingServer.canvas_item_add_polygon(item, cast, PackedColorArray([Color(0, 0, 0, 0.42)]))
		if shape == "":
			var y := 0.0
			while y < rect.size.y:
				var x := 0.0
				var high := minf(rect.size.y - y, size.y - from.y)
				while x < rect.size.x:
					var piece := Vector2(minf(rect.size.x - x, size.x - from.x), high)
					RenderingServer.canvas_item_add_texture_rect_region(item, Rect2(rect.position + Vector2(x, y), piece), tex.get_rid(), Rect2(from, piece))
					x += piece.x
				y += high
		else:
			var uvs := PackedVector2Array()
			for p in points:
				uvs.append((p - rect.position + from) / size)
			RenderingServer.canvas_item_add_polygon(item, points, PackedColorArray([Color.WHITE]), uvs, tex.get_rid())
		if line.a > 0.0 and minf(rect.size.x, rect.size.y) > 40.0:
			if shape == "":  # under the frame drawn next, so the wash has no edge of its own
				RenderingServer.canvas_item_add_rect(item, rect.grow(-9.0), WASH[paint])
			var frame := _points(rect.grow(-9.0 if shape == "" else -13.0))
			frame.append(frame[0])
			frame.append(frame[1])
			RenderingServer.canvas_item_add_polyline(item, frame, PackedColorArray([line]), 4.0)


## Black and yellow hazard tape; share is how much of it has been painted.
class Tape extends Control:
	var share := 1.0:
		set(v):
			share = v
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("#191714"))
		var width := size.x * share
		if width < 1.0:
			return
		var clip := PackedVector2Array([Vector2.ZERO, Vector2(width, 0), Vector2(width, size.y), Vector2(0, size.y)])
		var lean := size.y * 0.47
		var x := -92.0
		while x < width + 92.0:
			var stripe := PackedVector2Array([Vector2(x + lean, 0), Vector2(x + lean + 50, 0), Vector2(x + 50, size.y), Vector2(x, size.y)])
			for piece in Geometry2D.intersect_polygons(stripe, clip):
				if piece.size() >= 3 and not Geometry2D.triangulate_polygon(piece).is_empty():
					draw_colored_polygon(piece, Color("#c59b34"))
			x += 101.0
