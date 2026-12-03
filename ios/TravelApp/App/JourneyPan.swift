import SwiftUI
import UIKit
import TravelCore

// Observe the same scroll surface; never attach day navigation to the split list.
struct JourneyPan:UIViewRepresentable {
    let enabled:Bool
    var navigatesDays=true
    let move:(JourneyMove)->Void
    let progress:(Double)->Void
    func makeCoordinator()->Coordinator {Coordinator()}
    func makeUIView(context:Context)->Probe {
        let view=Probe();view.isUserInteractionEnabled=false
        return view
    }
    func updateUIView(_ view:Probe,context:Context) {
        let c=context.coordinator;c.move=navigatesDays ? move:nil;c.progress=progress
        c.pan.isEnabled=enabled
        view.locate = { [weak view,weak c] in
            guard let view,let c else {return}
            var parent=view.superview
            while let current=parent {
                if let scroll=current as? UIScrollView,scroll.bounds.width>0,scroll.bounds.height>0 {c.attach(scroll);return}
                parent=current.superview
            }
        }
        view.locate?()
    }
    static func dismantleUIView(_ view:Probe,coordinator:Coordinator) {view.locate=nil;coordinator.detach()}
    final class Probe:UIView {
        var locate:(()->Void)?
        override func didMoveToSuperview() {super.didMoveToSuperview();locate?()}
        override func didMoveToWindow() {super.didMoveToWindow();locate?()}
        override func layoutSubviews() {super.layoutSubviews();locate?()}
    }
    @MainActor final class Coordinator:NSObject,UIGestureRecognizerDelegate {
        weak var scroll:UIScrollView?
        var machine=JourneyGesture()
        var move:((JourneyMove)->Void)?
        var progress:((Double)->Void)?
        lazy var pan:UIPanGestureRecognizer = {
            let value=UIPanGestureRecognizer(target:self,action:#selector(handle(_:)))
            value.minimumNumberOfTouches=1;value.maximumNumberOfTouches=1
            value.delegate=self;value.cancelsTouchesInView=true
            return value
        }()
        override init() {
            super.init()
            NotificationCenter.default.addObserver(self,selector:#selector(cancel),name:UIApplication.willResignActiveNotification,object:nil)
        }
        func attach(_ value:UIScrollView) {
            guard scroll !== value else {return};detach();scroll=value;value.addGestureRecognizer(pan)
            #if DEBUG
            if ProcessInfo.processInfo.environment["KST_UI_TEST_JOURNEY_PROBE"] == "1" {value.accessibilityValue="gesture-ready"}
            #endif
        }
        func detach() {scroll?.removeGestureRecognizer(pan);scroll=nil;machine.cancel()}
        @objc func cancel() {machine.cancel();progress?(0);let enabled=pan.isEnabled;pan.isEnabled=false;pan.isEnabled=enabled}
        func gestureRecognizer(_ gestureRecognizer:UIGestureRecognizer,shouldReceive touch:UITouch)->Bool {
            guard let scroll else {return false}
            #if DEBUG
            if ProcessInfo.processInfo.environment["KST_UI_TEST_JOURNEY_PROBE"] == "1" {print("Journey touch start: touches=\(pan.numberOfTouches), offset=\(scroll.contentOffset), size=\(scroll.contentSize), viewport=\(scroll.bounds.size)")}
            #endif
            if pan.numberOfTouches>0 {machine.cancel();return true}
            let bottom=scroll.contentOffset.y+scroll.bounds.height-scroll.adjustedContentInset.bottom>=scroll.contentSize.height-2
            machine.begin(atBottom:bottom && !scroll.isDecelerating)
            return true
        }
        func gestureRecognizer(_ a:UIGestureRecognizer,shouldRecognizeSimultaneouslyWith b:UIGestureRecognizer)->Bool {
            b === scroll?.panGestureRecognizer
        }
        @objc func handle(_ recognizer:UIPanGestureRecognizer) {
            let delta=recognizer.translation(in:scroll),velocity=recognizer.velocity(in:scroll)
            switch recognizer.state {
            case .began,.changed:
                machine.update(dx:delta.x,dy:delta.y,touches:recognizer.numberOfTouches)
                progress?(machine.pullDistance)
            case .ended:
                let action=machine.end(dx:delta.x,dy:delta.y,velocityX:velocity.x)
                #if DEBUG
                if ProcessInfo.processInfo.environment["KST_UI_TEST_JOURNEY_PROBE"] == "1" {print("Journey gesture end: delta=\(delta), action=\(String(describing:action))")}
                #endif
                progress?(0);if let action {move?(action)}
            case .cancelled,.failed:machine.cancel();progress?(0)
            default:break
            }
        }
    }
}
