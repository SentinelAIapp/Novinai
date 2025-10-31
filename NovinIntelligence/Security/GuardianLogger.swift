//
// Copyright © 2025 NovinIntelligence, Inc. All rights reserved.
//
import Foundation
import os.log

/// Simple logger stub to replace removed Guardian logger
enum GuardianLogger {
    enum Category {
        case general
        case error
        case security
    }
    
    static func info(_ message: String, category: Category) {
        let logger = Logger(subsystem: "com.novinintelligence", category: "\(category)")
        logger.info("\(message)")
    }
    
    static func warning(_ message: String, category: Category) {
        let logger = Logger(subsystem: "com.novinintelligence", category: "\(category)")
        logger.warning("\(message)")
    }
    
    static func error(_ message: String, category: Category) {
        let logger = Logger(subsystem: "com.novinintelligence", category: "\(category)")
        logger.error("\(message)")
    }
    
    static func critical(_ message: String, category: Category) {
        let logger = Logger(subsystem: "com.novinintelligence", category: "\(category)")
        logger.critical("\(message)")
    }
}

