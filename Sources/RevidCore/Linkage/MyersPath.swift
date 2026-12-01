/// E44: Myers' O(ND) difference algorithm in its linear-space form (middle snakes, Myers 1986
/// §4b), over interned lines. On a tie the forward search moves right (a deletion) rather than
/// down, so the result depends on the two texts alone (NFR-1).
struct MyersPath {
    /// A point of the edit graph: `x` old lines and `y` new lines consumed.
    struct Point: Hashable {
        var x: Int
        var y: Int
    }

    /// A rectangle of the edit graph still to be searched.
    struct Box {
        var left: Int
        var top: Int
        var right: Int
        var bottom: Int

        var width: Int { right - left }
        var height: Int { bottom - top }
        var size: Int { width + height }
        var delta: Int { width - height }
    }

    /// The two ends of a middle snake: one non-diagonal move and the diagonal run beside it.
    struct Snake {
        var start: Point
        var end: Point
    }

    let old: [Int]
    let new: [Int]

    /// The edit steps from the top left to the bottom right of `box`.
    func edits(in box: Box) -> [LineEdit.Kind] {
        guard let points = path(box) else {
            return []
        }
        var kinds: [LineEdit.Kind] = []
        for (from, to) in zip(points, points.dropFirst()) {
            var point = from
            walkDiagonal(&point, to: to, into: &kinds)
            let across = to.x - point.x
            let down = to.y - point.y
            if across < down {
                kinds.append(.insert)
                point.y += 1
            } else if across > down {
                kinds.append(.delete)
                point.x += 1
            }
            walkDiagonal(&point, to: to, into: &kinds)
        }
        return kinds
    }

    private func walkDiagonal(_ point: inout Point, to end: Point, into kinds: inout [LineEdit.Kind]) {
        while point.x < end.x, point.y < end.y, old[point.x] == new[point.y] {
            kinds.append(.equal)
            point.x += 1
            point.y += 1
        }
    }

    /// The corner points of a shortest path through `box`; `nil` for an empty box.
    private func path(_ box: Box) -> [Point]? {
        guard let snake = middleSnake(box) else {
            return nil
        }
        let head = path(Box(left: box.left, top: box.top, right: snake.start.x, bottom: snake.start.y))
        let tail = path(Box(left: snake.end.x, top: snake.end.y, right: box.right, bottom: box.bottom))
        return (head ?? [snake.start]) + (tail ?? [snake.end])
    }

    private func middleSnake(_ box: Box) -> Snake? {
        guard box.size > 0 else {
            return nil
        }
        let limit = (box.size + 1) / 2
        let offset = limit + 1
        var forward = [Int](repeating: 0, count: 2 * limit + 3)
        var backward = [Int](repeating: 0, count: 2 * limit + 3)
        forward[1 + offset] = box.left
        backward[1 + offset] = box.bottom
        for depth in 0...limit {
            if let snake = forwards(box, depth: depth, forward: &forward, backward: backward) {
                return snake
            }
            if let snake = backwards(box, depth: depth, forward: forward, backward: &backward) {
                return snake
            }
        }
        return nil
    }

    private func forwards(_ box: Box, depth: Int, forward: inout [Int], backward: [Int]) -> Snake? {
        let offset = (forward.count - 3) / 2 + 1
        for diagonal in stride(from: depth, through: -depth, by: -2) {
            let reverse = diagonal - box.delta
            var x: Int
            let startX: Int
            let movesDown = diagonal == -depth
                || (diagonal != depth && forward[diagonal - 1 + offset] < forward[diagonal + 1 + offset])
            if movesDown {
                x = forward[diagonal + 1 + offset]
                startX = x
            } else {
                startX = forward[diagonal - 1 + offset]
                x = startX + 1
            }
            var y = box.top + (x - box.left) - diagonal
            let startY = (depth == 0 || x != startX) ? y : y - 1
            while x >= box.left, y >= box.top, x < box.right, y < box.bottom, old[x] == new[y] {
                x += 1
                y += 1
            }
            forward[diagonal + offset] = x
            if !box.delta.isMultiple(of: 2), abs(reverse) < depth, y >= backward[reverse + offset] {
                return Snake(start: Point(x: startX, y: startY), end: Point(x: x, y: y))
            }
        }
        return nil
    }

    private func backwards(_ box: Box, depth: Int, forward: [Int], backward: inout [Int]) -> Snake? {
        let offset = (backward.count - 3) / 2 + 1
        for reverse in stride(from: depth, through: -depth, by: -2) {
            let diagonal = reverse + box.delta
            var y: Int
            let startY: Int
            let movesUp = reverse == -depth
                || (reverse != depth && backward[reverse - 1 + offset] > backward[reverse + 1 + offset])
            if movesUp {
                y = backward[reverse + 1 + offset]
                startY = y
            } else {
                startY = backward[reverse - 1 + offset]
                y = startY - 1
            }
            var x = box.left + (y - box.top) + diagonal
            let startX = (depth == 0 || y != startY) ? x : x + 1
            while x > box.left, y > box.top, x <= box.right, y <= box.bottom, old[x - 1] == new[y - 1] {
                x -= 1
                y -= 1
            }
            backward[reverse + offset] = y
            if box.delta.isMultiple(of: 2), abs(diagonal) <= depth, x <= forward[diagonal + offset] {
                return Snake(start: Point(x: x, y: y), end: Point(x: startX, y: startY))
            }
        }
        return nil
    }
}
