import Foundation

public enum JourneyMove:Equatable,Sendable {case next,previous,pullNext}
public struct JourneyGesture:Sendable {
    private enum Axis {case undecided,horizontal,pull,rejected}
    private var axis:Axis = .rejected
    private var atBottom=false
    public private(set) var pullDistance:Double=0
    public init() {}
    public mutating func begin(atBottom:Bool) {self.atBottom=atBottom;axis = .undecided;pullDistance=0}
    public mutating func cancel() {axis = .rejected;pullDistance=0}
    public mutating func update(dx:Double,dy:Double,touches:Int=1) {
        guard touches == 1,dx.isFinite,dy.isFinite else {cancel();return}
        if axis == .undecided, max(abs(dx),abs(dy)) >= 12 {
            if abs(dx) >= abs(dy)*1.4 {axis = .horizontal}
            else if atBottom && dy < 0 && abs(dy) >= abs(dx) {axis = .pull}
            else {axis = .rejected}
        }
        pullDistance=axis == .pull ? max(0,-dy):0
    }
    public mutating func end(dx:Double,dy:Double,velocityX:Double) -> JourneyMove? {
        update(dx:dx,dy:dy)
        defer {cancel()}
        // HTML calibration baseline, not a final product threshold; tune only with gesture evidence.
        if axis == .horizontal,abs(dx)>84 || (abs(dx)>40 && abs(velocityX)>500) {return dx<0 ? .next:.previous}
        if axis == .pull,pullDistance>=110 {return .pullNext}
        return nil
    }
}
