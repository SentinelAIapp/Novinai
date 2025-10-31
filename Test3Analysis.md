# Test 3 Deep Dive Analysis

## Event Data Given to SDK

```json
{
    "timestamp": <3 PM timestamp>,
    "home_mode": "home",
    "events": [{
        "type": "motion",
        "confidence": 0.8,
        "timestamp": <3 PM timestamp>,
        "location": "living_room"
    }]
}
```

**Key Points:**
- Home mode: **home** (residents expected)
- Time: **3 PM (daytime)**
- Event type: **motion** (NOT "person" - just sensor trigger)
- Location: **living_room** (interior zone)
- No person detected, no door events, no entry validation

---

## Step-by-Step Processing

### 1. Context Extraction

**Result:**
- Person Type: `unknown` (no "person" event detected, just motion)
- Zone Type: `interior` ("living_room" contains "living" → interior zone)
- Time of Day: `daytime` (hour 15 = 3 PM, which is 7 AM - 7 PM)
- Home Mode: `home`
- Has Valid Entry: `false` (no door/key events)
- Is Known Face: `false` (no person event at all)
- Zone Count: `1`

**Why these values:**
- Motion sensor ≠ Person detection, so personType defaults to `.unknown`
- "living_room" matches interior zone keywords (line 176 in ContextExtractor.swift)
- 3 PM falls in daytime range (7 AM - 7 PM)

### 2. Intent Recognition

**Current Flow (AFTER FIX):**
1. ❌ Not break-in (fix applied - checks home mode + time)
2. ✅ Falls through to `.suspicious` (line 138-142 in IntentEngine.swift)

**Intent Result:**
- Intent: `.suspicious(confidence: 0.55)`
- Reason: Default fallback for "unknown person" on property

**Why it's suspicious (not resident):**
- No person event detected (just motion)
- No known face
- No valid entry method
- Interior + unknown = suspicious pattern

### 3. Threat Assessment

**Scoring Process:**
1. Base score: `0.65` (suspicious intent, line 92)
2. Interior multiplier: `0.65 × 1.25 = 0.8125` (line 114-115)
3. Cap applied: `min(0.79, 0.8125) = 0.79` (line 156)
4. Final score: `0.79`

**Threat Level Mapping:**
- Score 0.79 → `ELEVATED` (threshold: 0.60 - 0.80, line 164)

---

## Root Cause: Why ELEVATED?

**Primary Issue:**
The ThreatAssessor treats ANY interior + unknown person as high risk, regardless of:
- ✅ Home mode being "home" (should lower risk)
- ✅ Daytime hours (should lower risk)
- ✅ Just motion sensor (not actual person detection)

**The problematic logic:**
```swift
// Line 114-115 in ThreatAssessor.swift
if context.zoneType == .interior {
    score *= 1.25  // Always multiplies, even for home mode + daytime!
    riskFactors.append("interior access (breach confirmed)")
}
```

**Why This Is Wrong:**
- Interior motion during **home mode** is NORMAL (residents, pets, etc.)
- Interior motion during **daytime** is EXPECTED (people live there!)
- Motion sensor alone ≠ person detection (could be pet, AC, shadow, etc.)

---

## Why Summary Says "Nighttime Hours"

**BUG IDENTIFIED:**
The summary checks `context.timeOfDay == .night`, but the context might not be correctly extracting time from the event timestamp. The test shows it's daytime but summary says nighttime.

**Location:** Line 255 in NovinIntelligence.swift
```swift
if isNighttime {  // This is checking context.timeOfDay == .night
    summary += "During nighttime hours, "
}
```

But context extraction shows `timeOfDay: daytime` correctly. This suggests either:
1. Different context object being passed
2. Time extraction bug
3. Context not being updated correctly

---

## Summary

**Test 3 Input:** Routine daytime motion in living room during "home" mode

**What Should Happen:**
- Intent: `.resident` or `.passingBy` (low threat)
- Threat Level: **LOW** (routine activity)
- Score: **< 0.40** (normal resident activity)

**What Actually Happens:**
- Intent: `.suspicious` (because no person event = unknown)
- Threat Level: **ELEVATED** (because interior × 1.25 multiplier)
- Score: **0.79** (too high for routine activity)

**Main Problems:**
1. Motion-only events treated as "person" unknown
2. Interior multiplier applies even during home mode + daytime
3. No check for "home mode = expected activity"
4. Motion sensor ≠ Person detection should be recognized


