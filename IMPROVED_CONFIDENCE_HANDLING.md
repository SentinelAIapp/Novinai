# Improved Confidence Handling: Smart Inference When Missing

## 🎯 **Priority: Missing Confidence is the Default Case**

Since **most brands won't provide confidence**, the SDK now **intelligently infers** confidence from event context instead of using a blind 0.5 default.

---

## 🧠 **Smart Confidence Inference**

### **When Confidence is Missing, AI Now:**

1. **Analyzes Event Type** to infer reliability:
   - **Critical events** (smoke, glass_break, fire) → **0.85 confidence**
   - **High reliability** (doorbell, door, face detection) → **0.70 confidence**
   - **Low reliability** (motion-only, sound) → **0.45 confidence**

2. **Considers Location Context**:
   - **Interior + motion-only** → **0.40 confidence** (likely pet/environmental)
   - **Perimeter + motion-only** → **0.50 confidence** (slightly more reliable)

3. **Accounts for Multiple Events**:
   - **2+ events** → **+0.10 confidence boost** (corroborating evidence)

4. **Uses Metadata Hints**:
   - **Multiple sensors triggered** → **+0.15 confidence boost**
   - **person_detected flag** → **+0.15 confidence boost**

---

## 📊 **Confidence Inference Examples**

### Example 1: **Motion-Only Event (No Confidence)**

**Input:**
```json
{
  "events": [{
    "type": "motion",
    "metadata": {"location": "living_room"}
    // ❌ No confidence
  }]
}
```

**AI Inference:**
- Event type: `motion` → Low reliability → 0.45 base
- Location: `living_room` → Interior → 0.40 final
- **Result:** **0.40 confidence** (lower than old 0.5 default)
- **Effect:** More conservative, triggers `.passingBy` classification (< 0.60)

---

### Example 2: **Glass Break Event (No Confidence)**

**Input:**
```json
{
  "events": [{
    "type": "glass_break",
    "metadata": {"location": "front_window"}
    // ❌ No confidence
  }]
}
```

**AI Inference:**
- Event type: `glass_break` → Critical type → **0.85 confidence**
- **Result:** **0.85 confidence** (much higher than old 0.5 default)
- **Effect:** Takes threat seriously, appropriate threat level

---

### Example 3: **Doorbell + Motion (No Confidence)**

**Input:**
```json
{
  "events": [
    {"type": "doorbell", "metadata": {"location": "front_door"}},
    {"type": "motion", "metadata": {"location": "front_door"}}
    // ❌ No confidence
  ]
}
```

**AI Inference:**
- Event types: `doorbell` (high reliability) → 0.70 base
- Multiple events: +0.10 boost → **0.80 confidence**
- **Result:** **0.80 confidence** (higher because of corroboration)
- **Effect:** More confident assessment, appropriate threat level

---

### Example 4: **Motion with Person Detection Flag**

**Input:**
```json
{
  "events": [{
    "type": "motion",
    "metadata": {
      "location": "driveway",
      "person_detected": true
    }
    // ❌ No confidence
  }]
}
```

**AI Inference:**
- Event type: `motion` → 0.45 base
- Location: `driveway` → Perimeter → 0.50
- Person detected flag: +0.15 boost → **0.65 confidence**
- **Result:** **0.65 confidence** (moderate, accounts for person detection)
- **Effect:** Appropriate threat assessment

---

## 🔄 **Comparison: Old vs New**

| Scenario | Old Default | New Inference | Impact |
|---------|------------|---------------|--------|
| **Motion-only (interior)** | 0.50 | **0.40** | More conservative, fewer false alarms |
| **Motion-only (perimeter)** | 0.50 | **0.50** | Same conservative approach |
| **Glass break** | 0.50 | **0.85** | Takes critical events seriously |
| **Smoke detection** | 0.50 | **0.85** | Proper emergency response |
| **Doorbell** | 0.50 | **0.70** | Higher confidence for specific detection |
| **Multiple events** | 0.50 | **0.60-0.75** | Accounts for corroboration |
| **Person detected flag** | 0.50 | **0.65-0.75** | Uses available metadata |

---

## ✅ **Benefits**

1. **🎯 Context-Aware** - Infers confidence from event characteristics
2. **🛡️ Conservative by Default** - Low reliability events get lower confidence
3. **⚡ Critical Events Respected** - Smoke/glass break get high confidence automatically
4. **📊 Uses Available Data** - Leverages metadata hints when provided
5. **🔄 Adaptive** - Multiple events boost confidence (corroboration)

---

## 🧪 **Testing**

Run `DirectTest` to verify:
- Motion-only events → Lower confidence → Lower threat
- Critical events → Higher confidence → Appropriate threat
- Multiple events → Higher confidence → Better assessment

---

## 📝 **Code Location**

**File:** `NovinIntelligence/Intelligence/ContextExtractor.swift:235-304`

**Key Logic:**
- Line 251-253: Starts with conservative 0.5 base
- Line 257-274: Infers from event type reliability
- Line 277-283: Adjusts for location context
- Line 286-288: Boosts for multiple events
- Line 291-301: Uses metadata hints

---

## 🎯 **Impact on Threat Assessment**

**Lower Confidence (< 0.60)**:
- ✅ Triggers `.passingBy` classification (not `.suspicious`)
- ✅ Shows alternative explanations
- ✅ More conservative threat levels
- ✅ Fewer false alarms

**Higher Confidence (>= 0.70)**:
- ✅ Appropriate threat assessment
- ✅ Critical events taken seriously
- ✅ Less uncertainty messaging
- ✅ Proper emergency response

---

## 💡 **Key Takeaway**

**Missing confidence is now handled intelligently, not blindly.**

The AI analyzes:
- ✅ What happened (event type)
- ✅ Where it happened (location)
- ✅ How many indicators (event count)
- ✅ Available metadata (person flags, sensors)

And infers appropriate confidence, making the SDK **robust even when brands don't provide confidence values**.

