import Foundation
let cam=PitchCamera(params:[1300,-0.05,0.02,0.01,0.1,-5,2.4],width:1080,height:1920)
func image(_ p:Vec3)->ImagePoint { cam.project(p).point }
let taps=PitchTaps(bowlerStumpsBase:image(Vec3(0,0,0)),bowlerCreaseLeft:image(Vec3(-1.32,1.22,0)),bowlerCreaseRight:image(Vec3(1.32,1.22,0)),batterStumpsBase:image(Vec3(0,20.12,0)),batterCreaseLeft:image(Vec3(-1.32,18.9,0)),batterCreaseRight:image(Vec3(1.32,18.9,0)),bowlerStumpsTop:image(Vec3(0,0,0.711)),batterStumpsTop:image(Vec3(0,20.12,0.711)))
let cal=try PitchCalibration.fit(taps,width:1080,height:1920)
let params=[0.1,1.0,2.0,0.0,30.0,-1.0,-8.0]
let drag=BallKind.leather.dragK
var lo=0.0,hi=1.0
for _ in 0..<45 { let mid=(lo+hi)/2;if BallSpeed.fly(params,[0,mid],k:drag).pos[1].z > 0.036 {lo=mid} else {hi=mid} }
let end=(lo+hi)/2
let times=(0...Int(floor(end*240))).map{Double($0)/240}+[end]
let path=BallSpeed.fly(params,times,k:drag).pos
let points=zip(path,times).map{ p,t in BallTrackPoint(time:t,u:image(p).u,v:image(p).v,diameter:12,contrast:60) }
let ball=TrackedBall(points:points,extendedCount:0,bounce:points.last,noBounce:nil)
let reading=try BallSpeed.measure(ball,calibration:cal,fps:240,ballType:.leather).get()
let fixture:[String:Any]=["source":"CRCore Swift original BallMath/PitchCalibration/BallSpeed, compiled 2026-10-12", "cameraParams":cal.camera.params,"rms":cal.rmsErrorPx,"covariance":cal.covariance,"homography":cal.camera.contractHomography(battingHand:.right)!,"region":try JSONSerialization.jsonObject(with:JSONEncoder().encode(cal.flightRegion())),"taps":taps.correspondences.map{["image":[$0.0.u,$0.0.v],"world":[$0.1.x,$0.1.y,$0.1.z]]},"points":try JSONSerialization.jsonObject(with:JSONEncoder().encode(points)),"speed":["kph":reading.kph,"lowKph":reading.lowKph,"highKph":reading.highKph,"confidence":reading.confidence,"verticalAccel":reading.verticalAccel,"frames":reading.frames,"rmsPx":reading.rmsPx,"budget":try JSONSerialization.jsonObject(with:JSONEncoder().encode(reading.budget))]]
let data=try JSONSerialization.data(withJSONObject:fixture,options:[.prettyPrinted,.sortedKeys]);print(String(data:data,encoding:.utf8)!)
