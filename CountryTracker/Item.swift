//
//  Item.swift
//  CountryTracker
//
//  Created by Bahaa on 18/02/1448 AH.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
