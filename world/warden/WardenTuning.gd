extends RefCounted

const PATROL_SPEED := 0.79
const CHASE_SPEED := 6.1
const RUN_ACCEL := 15.5
const BRAKE := 31.0
const TURN_SPEED := 4.3
const SPRINT_CLIP_RATE := 1.31
const MELEE_CLIP_RATE := 1.29
const PALM_CLIP_RATE := 1.03
const HIT_CLIP_RATE := 1.48
const PATROL_PAUSE := 2.60
const ALERT_TIME := 14.0
const NOTICE_RADIUS := 14.0
const INSPECT_RADIUS := 6.8
const WATCH_COOLDOWN := 11.0
const OCCLUSION_GRACE := 0.35
const THINK_STEP := 0.05
const SIGHT_STEP := 0.10
const SEARCH_TIME := 4.2
const HIT_GUARD := 1.05

const SWEEP := &"Sword_Attack"
const HEAVY := &"Sword_Regular_C"
const LUNGE := &"Sword_Dash"
const STRIKE_RANGE := {SWEEP: 1.83, HEAVY: 1.98, LUNGE: 2.10}
const SWING_DISTANCE := 1.62
const LUNGE_DISTANCE := 2.1
const MELEE_ARC_DOT := 0.62
const PALM_RANGE := 54.0
const PALM_MIN := 2.8
const PALM_ON_DECK := 9.0
const PALM_COOLDOWN := 3.5
const CLOSE_DISTANCE := 1.12
