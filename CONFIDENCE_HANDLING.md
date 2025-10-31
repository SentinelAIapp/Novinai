# Confidence Handling: What Happens When Brands Don't Provide Confidence

## Default Behavior When Confidence is Missing

### 📊 **Default Value: 0.5 (50%)**

**Location:** `ContextExtractor.swift:247`

```swift
// Extract confidence
var avgConfidence = 0.0
var confCount = 0
for event in events {
    if let conf = event["confidence"] as? Double {
        avgConfidence += conf
        confCount += 1
    }
}
if confCount > 0 {
    avgConfidence /= Double(confCount)
} else {
    avgConfidence = 0.5  // ⭐ DEFAULT when no confidence provided
}
```

**Also in:** `NovinIntelligence.swift:508` (UnifiedEvent creation)
```swift
confidence: (eventDict["confidence"] as? Double) ?? 0.5
```

**Also in:** `CoreML/FeatureExtractor.swift:146`
```swift
let confidence = (data["confidence"] as? Double) ?? (event["confidence"] as? Double) ?? 0.5
```

---

## How AI Responds to Missing/Low Confidence

### 🎯 **Confidence Thresholds**

| Confidence Range | Classification | AI Behavior |
|-----------------|---------------|-------------|
| **0.9 - 1.0** | Very High | No alternative explanations shown, decisive action |
| **0.75 - 0.9** | High | Standard assessment, may mention moderate confidence |
| **0.5 - 0.75** | Moderate | Shows alternatives, mentions uncertainty |
| **0.4 - 0.5** | Low | Heavy emphasis on alternatives, "could be sensor issue" |
| **< 0.4** | Very Low | Treated as likely false positive (pet/environmental) |

### 🔍 **Specific Handling Logic**

#### 1. **Low Confidence Interior Motion** (< 0.60)
**Location:** `IntentEngine.swift:133-139`

```swift
// MOTION-ONLY IN INTERIOR (could be pet, environmental, or resident)
if context.zoneType == .interior && 
   context.personType == .unknown &&
   context.confidence < 0.60 {
    // Low confidence interior motion = likely environmental/pet
    return .passingBy(confidence: 0.60)
}
```

**Impact:** With default 0.5 confidence:
- ✅ **WILL trigger** this rule (< 0.60)
- ✅ Classified as `.passingBy` instead of `.suspicious`
- ✅ Lower threat level automatically

#### 2. **Uncertainty Transparency** (< 0.85)
**Location:** `NovinIntelligence.swift:468-487`

```swift
// Alternative possibilities - show transparency about uncertainty
if intent.confidence < 0.85 {
    reasoning += "**Other possibilities to consider:** "
    var alternatives: [String] = []
    
    alternatives.append("This could be a family member or authorized person...")
    alternatives.append("There's a small chance a sensor could be misreading...")
    
    reasoning += "That's why I'm not at 100% certainty - I always consider 
                   alternative explanations when the evidence isn't absolutely clear."
}
```

**Impact:** With default 0.5 confidence:
- ✅ **WILL trigger** this transparency (< 0.85)
- ✅ Shows alternative explanations
- ✅ User understands AI is uncertain

#### 3. **Reasoning Confidence Phrases**
**Location:** `Narrative/PhraseBanks.swift:185-210`

```swift
case (0.5..<0.75, .watchful):
    return "Moderate confidence"
case (0.5..<0.75, .alert):
    return "Confidence: Moderate"
case (..<0.5, .reassuring):
    return "might be a sensor glitch"
case (..<0.5, _):
    return "Low confidence - could be sensor issue"
```

**Impact:** With default 0.5 confidence:
- Shows "Moderate confidence" in summaries
- May suggest "could be sensor issue" if < 0.5

#### 4. **Bayesian Confidence Adjustments**
**Location:** `Bayesian/BayesianModels.swift:103`

```swift
else if confidence < 0.50 { likelihood -= 0.10 }
```

**Impact:** With default 0.5 confidence:
- ⚠️ Borderline - doesn't trigger reduction
- Would need < 0.5 to reduce likelihood

#### 5. **Uncertainty Detection** (< 0.65)
**Location:** `Intelligence/UncertaintyDetector.swift:30`

```swift
static let confidenceThreshold: Double = 0.65
// Below this confidence indicates uncertainty
```

**Impact:** With default 0.5 confidence:
- ✅ **WILL trigger** uncertainty detection (< 0.65)
- ✅ May apply delayed reasoning
- ✅ More cautious assessment

---

## Real-World Scenarios

### Scenario 1: **Brand Doesn't Provide Confidence**

**Input:**
```json
{
  "timestamp": 1234567890,
  "home_mode": "home",
  "events": [{
    "type": "motion",
    "timestamp": 1234567890,
    "metadata": {"location": "living_room"}
    // ❌ No "confidence" field
  }]
}
```

**AI Processing:**
1. ✅ Confidence defaults to **0.5** (50%)
2. ✅ Interior + Unknown + 0.5 → Classified as `.passingBy` (low threat)
3. ✅ Reasoning shows alternatives: "could be pet, environmental, or resident"
4. ✅ Threat level: **LOW** (not elevated)
5. ✅ Summary mentions "moderate confidence"

**Result:** ✅ **Safe, conservative assessment**

---

### Scenario 2: **Brand Provides Low Confidence (0.3)**

**Input:**
```json
{
  "events": [{
    "type": "motion",
    "confidence": 0.3,  // Low confidence
    "metadata": {"location": "living_room"}
  }]
}
```

**AI Processing:**
1. ✅ Confidence is **0.3** (30%)
2. ✅ < 0.60 threshold → Classified as `.passingBy`
3. ✅ < 0.50 threshold → Shows "Low confidence - could be sensor issue"
4. ✅ Likely treated as environmental/pet
5. ✅ Threat level: **LOW**

**Result:** ✅ **Very conservative, unlikely to alarm**

---

### Scenario 3: **Brand Provides High Confidence (0.95)**

**Input:**
```json
{
  "events": [{
    "type": "motion",
    "confidence": 0.95,  // High confidence
    "metadata": {"location": "living_room"}
  }]
}
```

**AI Processing:**
1. ✅ Confidence is **0.95** (95%)
2. ✅ > 0.60 threshold → Goes through normal suspicious logic
3. ✅ No alternative explanations (>= 0.85)
4. ✅ Higher threat score (confidence boosts assessment)
5. ✅ Threat level: Based on context (could be ELEVATED)

**Result:** ✅ **Trusts the high confidence, more decisive**

---

## Confidence Impact on Threat Scoring

### 📈 **How Confidence Affects Scores**

**Direct Impact:**
- Higher confidence → Higher threat scores
- Lower confidence → Lower threat scores (via de-escalation logic)

**Location:** `ThreatAssessor.swift` - Confidence is used in:
- Intent classification (affects which intent is chosen)
- Reasoning generation (transparency about uncertainty)
- Score calculation (lower confidence = more conservative)

**Example Flow:**
```
Input Confidence: 0.5 (default)
  ↓
Intent Classification: .passingBy (because < 0.60)
  ↓
Threat Score: LOW (starting point)
  ↓
Reasoning: "Moderate confidence - could be pet/environmental"
  ↓
Final Threat Level: LOW
```

---

## Best Practices for Brands

### ✅ **Recommended: Provide Confidence**

**Why:**
- Enables accurate threat assessment
- Allows AI to distinguish real threats from false positives
- Better user experience (appropriate alerts)

**What to Provide:**
```json
{
  "confidence": 0.85,  // 0.0 - 1.0 range
  // 0.9+ = Very high (clear detection)
  // 0.7-0.9 = High (confident)
  // 0.5-0.7 = Moderate (some uncertainty)
  // 0.3-0.5 = Low (ambiguous)
  // < 0.3 = Very low (likely noise)
}
```

### ⚠️ **If You Can't Provide Confidence**

**Default Behavior (0.5):**
- ✅ Safe - treats as moderate uncertainty
- ✅ Shows alternative explanations
- ✅ Conservative threat assessment
- ✅ Low false alarm rate

**Trade-offs:**
- ❌ May miss real threats if confidence should be high
- ❌ May over-alert if confidence should be low
- ❌ Less personalized experience

---

## Confidence Categories in Summaries

**Location:** `NovinIntelligence.swift:730`

```swift
let confText = confidence >= 0.8 ? "high confidence" 
             : (confidence >= 0.5 ? "moderate confidence" 
             : "low confidence")
```

**User Sees:**
- **Default 0.5:** "moderate confidence"
- **< 0.5:** "low confidence"
- **>= 0.8:** "high confidence"

---

## Summary

### 🎯 **When Confidence is Missing (Default 0.5):**

1. ✅ **Safe Default** - Treats as moderate uncertainty
2. ✅ **Low Threat** - Interior motion < 0.60 → `.passingBy` (not suspicious)
3. ✅ **Transparency** - Shows alternative explanations
4. ✅ **Conservative** - Lower false alarm rate
5. ✅ **Functional** - System still works, just less precise

### 📊 **Confidence Impact:**

| Confidence Value | Threat Level | Reasoning Style | Alternatives Shown |
|-----------------|-------------|----------------|-------------------|
| **0.9+** | Higher | Decisive | ❌ No |
| **0.7-0.9** | Normal | Standard | ⚠️ Maybe |
| **0.5 (default)** | Lower | Moderate | ✅ Yes |
| **< 0.5** | Low | Conservative | ✅ Yes |

### 💡 **Key Takeaway:**

**Missing confidence → Default 0.5 → Conservative assessment → Lower threat levels → More transparency**

The AI is **designed to err on the side of caution** when confidence is unknown or low, preventing false alarms while still functioning.

