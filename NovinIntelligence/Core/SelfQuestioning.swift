import Foundation

/// A system for self-questioning and outcome feedback to improve assessment reliability
class SelfQuestioning {
    // MARK: - Types
    
    /// Represents a question with its validation criteria and impact on assessment
    struct Question {
        let id: String
        let text: String
        let validationCriteria: (SecurityAssessment) -> Bool
        let confidenceImpact: Double
        let threatLevelImpact: Double
    }
    
    /// Represents the outcome of self-questioning process
    struct QuestioningOutcome {
        let passedQuestions: [Question]
        let failedQuestions: [Question]
        let confidenceAdjustment: Double
        let threatLevelAdjustment: Double
        let reasoning: String
    }
    
    // MARK: - Properties
    
    private var questions: [Question] = []
    private var feedbackLoop: [String: [Bool]] = [:] // Question ID to success history
    private let maxHistorySize = 100
    private let learningRate = 0.1
    
    // MARK: - Initialization
    
    init() {
        setupDefaultQuestions()
    }
    
    // MARK: - Question Management
    
    private func setupDefaultQuestions() {
        questions = [
            Question(
                id: "temporal_consistency",
                text: "Is the event timing consistent with historical patterns?",
                validationCriteria: { assessment in
                    // Check if event timing aligns with known patterns
                    guard let hour = Calendar.current.dateComponents([.hour], from: Date()).hour else { return true }
                    // Note: SecurityAssessment.ThreatLevel uses .elevated not .high
                    let isNightEvent = (hour >= 22 || hour < 6)
                    return !isNightEvent || assessment.confidence > 0.8
                },
                confidenceImpact: -0.2,
                threatLevelImpact: -0.1
            ),
            Question(
                id: "multi_sensor",
                text: "Is there corroborating evidence from multiple sensors?",
                validationCriteria: { assessment in
                    // Check for multi-sensor validation
                    // Note: assessment.features removed - using context instead
                    if let context = assessment.context {
                        return (context["correlated_events_count"] as? Double ?? 0) > 0
                    }
                    return true
                },
                confidenceImpact: -0.15,
                threatLevelImpact: -0.1
            ),
            Question(
                id: "contradiction_check",
                text: "Are there any contradicting events or evidence?",
                validationCriteria: { assessment in
                    // Check for contradictions
                    // Note: assessment.features removed - using context instead
                    if let context = assessment.context {
                        return (context["contradiction_count"] as? Double ?? 0) == 0
                    }
                    return true
                },
                confidenceImpact: -0.25,
                threatLevelImpact: -0.2
            ),
            Question(
                id: "reliability_check",
                text: "Do the involved sensors have good reliability scores?",
                validationCriteria: { assessment in
                    // Check sensor reliability
                    // Note: assessment.features removed - using context instead
                    if let context = assessment.context {
                        return (context["sensor_reliability"] as? Double ?? 1.0) > 0.7
                    }
                    return true
                },
                confidenceImpact: -0.2,
                threatLevelImpact: -0.1
            ),
            Question(
                id: "pattern_match",
                text: "Does this match known threat patterns?",
                validationCriteria: { assessment in
                    // Check against known patterns
                    // Note: assessment.features removed - using context instead
                    if let context = assessment.context {
                        return (context["pattern_match_score"] as? Double ?? 0) > 0.6
                    }
                    return true
                },
                confidenceImpact: -0.15,
                threatLevelImpact: -0.15
            )
        ]
    }
    
    // MARK: - Core Functionality
    
    /// Evaluates an assessment through self-questioning process
    /// - Parameter assessment: The security assessment to evaluate
    /// - Returns: The questioning outcome with adjustments and reasoning
    func evaluateAssessment(_ assessment: SecurityAssessment) -> QuestioningOutcome {
        var passedQuestions: [Question] = []
        var failedQuestions: [Question] = []
        var totalConfidenceAdjustment = 0.0
        var totalThreatLevelAdjustment = 0.0
        var reasoningParts: [String] = []
        
        for question in questions {
            if question.validationCriteria(assessment) {
                passedQuestions.append(question)
            } else {
                failedQuestions.append(question)
                totalConfidenceAdjustment += question.confidenceImpact
                totalThreatLevelAdjustment += question.threatLevelImpact
                reasoningParts.append("Failed: \(question.text)")
            }
        }
        
        let reasoning = reasoningParts.isEmpty ? 
            "All validation checks passed" : 
            "Adjustments needed: " + reasoningParts.joined(separator: "; ")
        
        return QuestioningOutcome(
            passedQuestions: passedQuestions,
            failedQuestions: failedQuestions,
            confidenceAdjustment: totalConfidenceAdjustment,
            threatLevelAdjustment: totalThreatLevelAdjustment,
            reasoning: reasoning
        )
    }
    
    /// Updates the feedback loop with assessment outcomes
    /// - Parameters:
    ///   - questionId: The ID of the question to update
    ///   - wasCorrect: Whether the question's assessment was correct
    func updateFeedback(questionId: String, wasCorrect: Bool) {
        var history = feedbackLoop[questionId] ?? []
        history.append(wasCorrect)
        
        // Keep history size bounded
        if history.count > maxHistorySize {
            history.removeFirst()
        }
        
        feedbackLoop[questionId] = history
        
        // Adjust question impacts based on feedback
        if let index = questions.firstIndex(where: { $0.id == questionId }) {
            let successRate = Double(history.filter { $0 }.count) / Double(history.count)
            let question = questions[index]
            
            // Adjust impacts based on success rate
            let newConfidenceImpact = question.confidenceImpact * (1.0 + (successRate - 0.5) * learningRate)
            let newThreatLevelImpact = question.threatLevelImpact * (1.0 + (successRate - 0.5) * learningRate)
            
            questions[index] = Question(
                id: question.id,
                text: question.text,
                validationCriteria: question.validationCriteria,
                confidenceImpact: newConfidenceImpact,
                threatLevelImpact: newThreatLevelImpact
            )
        }
    }
    
    /// Gets the success rate for a specific question
    /// - Parameter questionId: The ID of the question
    /// - Returns: The success rate (0.0 to 1.0) or nil if no history exists
    func getQuestionSuccessRate(_ questionId: String) -> Double? {
        guard let history = feedbackLoop[questionId], !history.isEmpty else {
            return nil
        }
        return Double(history.filter { $0 }.count) / Double(history.count)
    }
}