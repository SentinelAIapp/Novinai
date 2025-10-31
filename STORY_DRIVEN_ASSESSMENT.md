# Story-Driven Threat Assessment

## 🎯 **Core Principle: Threat Based on What Happened, Not Confidence**

The SDK now uses **STORY/PATTERN ANALYSIS** to determine threat levels, not confidence values.

---

## 📖 **How Story-Driven Assessment Works**

### **Step 0: Pattern Analysis (The Story)**

**What Happens:**
1. All events are analyzed as a **sequence** (the story)
2. `EventChainAnalyzer` detects patterns like:
   - **Glass Break → Motion** = Active Break-In
   - **Motion → Door → Interior Motion** = Intrusion Sequence
   - **Repeated Motion Multiple Zones** = Prowler Activity
   - **Doorbell → Brief Motion → Silence** = Package Delivery

**Key Patterns Detected:**
- `active_break_in` - Glass break followed by motion
- `forced_entry` - Multiple failed door attempts
- `intrusion_sequence` - Motion → Door → Interior roam
- `prowler_activity` - Repeated motion in multiple zones
- `package_delivery` - Doorbell + brief motion pattern
- `suspicious_loitering` - Lingering without clear purpose

### **Step 1: Context Extraction**

Extracts WHO/WHAT/WHERE/WHEN from events (context, not confidence).

### **Step 2: Intent Recognition**

Intent is **overridden by detected patterns** when a clear story emerges:
- Pattern "active_break_in" → Intent = `.breakIn`
- Pattern "prowler_activity" → Intent = `.suspicious`
- Pattern "package_delivery" → Intent = `.delivery`

### **Step 3: Threat Assessment**

Threat score is **adjusted by pattern threatDelta**:
- Pattern story tells the real threat level
- Confidence values are ignored for threat determination
- Story-based reasoning is added to explanation

---

## 🔄 **Flow Diagram**

```
Events → Pattern Analysis (Story) → Context → Intent (Pattern-Informed) → Threat (Story-Adjusted)
                                          ↓
                                    Confidence (not used for threat)
```

---

## 📊 **Example: Story-Driven Assessment**

### **Scenario: Glass Break + Motion (No Confidence Provided)**

**Input:**
```json
{
  "events": [
    {"type": "glass_break", "timestamp": 1234567890, "location": "front_window"},
    {"type": "motion", "timestamp": 1234567895, "location": "living_room"}
    // ❌ No confidence values
  ]
}
```

**Story Analysis:**
1. ✅ Pattern detected: **"active_break_in"**
2. ✅ Story: "Glass break followed by motion"
3. ✅ Threat delta: **+0.7** (pattern tells the story)

**Assessment:**
- Intent: `.breakIn` (from pattern, not confidence)
- Threat Level: **CRITICAL** (pattern story determines it)
- Reasoning: Includes pattern explanation

**Result:** Threat determined by **WHAT HAPPENED** (the story), not confidence.

---

## 🎯 **Key Benefits**

1. ✅ **Story-Driven** - Understands sequences and patterns
2. ✅ **Confidence-Independent** - Doesn't rely on confidence values
3. ✅ **Adaptive** - Learns from patterns, not numbers
4. ✅ **Transparent** - Explains the story behind the threat
5. ✅ **Robust** - Works even when brands don't provide confidence

---

## 🔧 **Code Changes**

**File:** `NovinIntelligence/NovinIntelligence.swift:164-234`

**Key Integration:**
- `EventChainAnalyzer.analyze()` runs FIRST
- Detected patterns inform intent recognition
- Pattern threatDelta adjusts final threat score
- Story reasoning added to explanation

**Confidence Handling:**
- Simple default: 0.5 when missing
- **NOT used** for threat determination
- Only used for display/transparency

---

## 💡 **Philosophy**

**OLD APPROACH:**
- Confidence → Threat Level
- Single event analysis
- Number-driven decisions

**NEW APPROACH:**
- **Story → Threat Level**
- Sequence/pattern analysis
- Event-driven, adaptive decisions

The AI now **reads the story** of what happened, not just numbers.

