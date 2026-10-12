import Foundation
public enum BallType { case leather,tennis }
public enum BattingHand { case left,right }
public struct Calibration { public enum Method { case tapStumpsBothEnds }; public var method:Method; public var imagePoints:[[Double]];public var extraImagePoints:[[Double]]? }
enum PoseConfidence { static func round(_ v:Double)->Double { (max(0,min(1,v))*100).rounded()/100 } }
