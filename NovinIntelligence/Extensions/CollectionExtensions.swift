import Foundation

extension Collection {
    func chunked(into size: Int) -> [[Element]] {
        return stride(from: 0, to: count, by: size).map {
            Array(self.dropFirst($0).prefix(size))
        }
    }
}