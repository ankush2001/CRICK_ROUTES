import Foundation
import AVFoundation
import CoreVideo
import CoreMedia

func make(_ path:String, rotation:Bool,long:Bool=false) async throws {
 let url=URL(fileURLWithPath:path);try? FileManager.default.removeItem(at:url)
 let writer=try AVAssetWriter(outputURL:url,fileType:.mp4)
 let input=AVAssetWriterInput(mediaType:.video,outputSettings:[AVVideoCodecKey:AVVideoCodecType.h264,AVVideoWidthKey:160,AVVideoHeightKey:120,
 AVVideoColorPropertiesKey:[AVVideoColorPrimariesKey:AVVideoColorPrimaries_ITU_R_709_2,AVVideoTransferFunctionKey:AVVideoTransferFunction_ITU_R_709_2,AVVideoYCbCrMatrixKey:AVVideoYCbCrMatrix_ITU_R_709_2],
 AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:4_000_000,AVVideoMaxKeyFrameIntervalKey:1,AVVideoProfileLevelKey:AVVideoProfileLevelH264BaselineAutoLevel]])
 if rotation {input.transform=CGAffineTransform(a:0,b:1,c:-1,d:0,tx:120,ty:0)}
 let adaptor=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:input,sourcePixelBufferAttributes:[kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,kCVPixelBufferWidthKey as String:160,kCVPixelBufferHeightKey as String:120])
 writer.add(input);guard writer.startWriting()else{throw writer.error!};writer.startSession(atSourceTime:.zero)
 let times:[Int64]=long ? (0..<10).map{Int64($0)*2_500_000} : [0,10000,25000,40000,60000,90000,120000,140000,160000,200000]
 for (i,t) in times.enumerated(){
  while !input.isReadyForMoreMediaData {try await Task.sleep(nanoseconds:1_000_000)}
  var optional:CVPixelBuffer?;CVPixelBufferCreate(kCFAllocatorDefault,160,120,kCVPixelFormatType_32BGRA,nil,&optional);let pb=optional!
  CVPixelBufferLockBaseAddress(pb,[]);let bytes=CVPixelBufferGetBaseAddress(pb)!.assumingMemoryBound(to:UInt8.self);let stride=CVPixelBufferGetBytesPerRow(pb)
  for y in 0..<120{for x in 0..<160{let p=bytes+y*stride+x*4
    let white = x>=20+i && x<40+i && y>=50 && y<70
    let val:UInt8 = white ? 240:64;p[0]=val;p[1]=val;p[2]=val;p[3]=255
  }}
  CVPixelBufferUnlockBaseAddress(pb,[])
  guard adaptor.append(pb,withPresentationTime:CMTime(value:t,timescale:1_000_000))else{throw writer.error!}
 }
 input.markAsFinished();await writer.finishWriting();if let error=writer.error{throw error}
}
try await make(CommandLine.arguments[1]+"/codec-vfr.mp4",rotation:false)
try await make(CommandLine.arguments[1]+"/codec-vfr-rotated.mp4",rotation:true)

try await make(CommandLine.arguments[1]+"/pose-no-person.mp4",rotation:false,long:true)
