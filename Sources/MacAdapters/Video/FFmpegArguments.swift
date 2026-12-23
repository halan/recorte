import CoreGraphics
import Foundation
import VideoStudio

extension RenderSettings {
  package func ffmpegArguments(
    _ input: URL, _ output: URL, pixels: CGSize = .zero, rate: Double = 30, frame: URL? = nil
  ) -> [String] {
    var v = ["setpts=PTS-STARTPTS"]
    if highlightClicks == true {
      let size = clickSize ?? 48
      for click in clicks ?? [] where click.time < end && click.time + 0.45 > start {
        let x = "iw*\(click.x)-\(size / 2)"
        let y = "ih*\(click.y)-\(size / 2)"
        let a = click.time - start
        v.append(
          "drawbox=x=\(x):y=\(y):w=\(size):h=\(size):color=0xFFCC00:t=3:enable='between(t,\(a),\(a+0.45))'"
        )
      }
    }
    if !cues.isEmpty, pixels.width >= 2, pixels.height >= 2 {
      let w = Int(pixels.width) / 2 * 2
      let h = Int(pixels.height) / 2 * 2
      let frameRate = rate.isFinite && rate > 0 ? min(rate, 120) : 30
      var scales = ["1"]
      var xs = ["0.5"]
      var ys = ["0.5"]
      for cue in cues where cue.end > start && cue.start < end {
        let a = cue.start - start
        let b = cue.end - start
        let t = "min(1,max(0,min(it-(\(a)),\(b)-it)/\(cue.ramp)))"
        let progress: String
        switch cue.transition ?? .smooth {
        case .smooth: progress = "((1-cos(PI*\(t)))/2)"
        case .linear: progress = t
        case .quick: progress = "(1-pow(1-\(t),3))"
        }
        scales.append("\(cue.amount - 1)*\(progress)")
        let focus = zoom == 1 ? "between(it,\(a),\(b))" : progress
        xs.append("\(focus)*(\(cue.x - 0.5))")
        ys.append("\(focus)*(\(cue.y - 0.5))")
      }
      let z = scales.joined(separator: "+")
      let x = xs.joined(separator: "+")
      let y = ys.joined(separator: "+")
      v += [
        "fps=\(frameRate)",
        "zoompan=z='\(zoom)*(\(z))':x='(iw-iw/zoom)*(\(x))':y='(ih-ih/zoom)*(\(y))':d=1:s=\(w)x\(h):fps=\(frameRate)",
      ]
    } else if zoom > 1 {
      v.append("crop=trunc(iw/\(zoom)/2)*2:trunc(ih/\(zoom)/2)*2")
      v.append("scale=trunc(iw*\(zoom)/2)*2:trunc(ih*\(zoom)/2)*2")
    }
    v.append("settb=AVTB,setpts=PTS/\(speed)")
    if !gif, let videoFPS, videoFPS > 0 {
      v.append("fps=\(videoFPS)")
    } else if !gif && speed > 1 && rate > 0 && rate.isFinite {
      v.append("fps=\(min(60, speed * rate))")
    }
    let size = width > 0 ? "min(iw\\,\(width))" : "iw"
    if frame != nil {
      let frameSize = frameSize(pixels: pixels)
      v.append("scale=\(Int(frameSize.width)):\(Int(frameSize.height))")
    } else {
      v.append("scale=trunc(\(size)/2)*2:-2")
    }
    if background && padding > 0 {
      v.append("pad=iw+\(padding * 2):ih+\(padding * 2):\(padding):\(padding):color=0x\(color)")
    }
    var a = [
      "-nostdin", "-loglevel", "error", "-n", "-ss", String(start), "-t", String(end - start), "-i",
      input.path,
    ]
    let layer = overlay.flatMap { $0.start < end && $0.start + $0.duration > start ? $0 : nil }
    if let layer {
      let frameSize = frameSize(pixels: pixels)
      let box = layer.box(in: frameSize, at: 0)
      let side = Int(box.width)
      let inset = background ? padding : 0
      let delay = max(0, layer.start - start) / speed
      let until = (layer.start + layer.duration - start) / speed
      a += ["-ss", String(max(0, start - layer.start)), "-i", layer.file]
      // Reserve an even margin so the shadow does not shift the intended crop on 4:2:0 output.
      let pad = max(2, Int(ceil(Double(side) * 0.07)) * 2)
      func boundary(_ offset: Double) -> String {
        let radius = Double(side / 2) * (layer.rounding ?? 1)
        let flat = Double(side / 2) - radius
        let x = "abs(X-W/2+0.5)-\(flat)"
        let y = "abs(Y-H/2+0.5-\(offset))-\(flat)"
        return "hypot(max(0,\(x)),max(0,\(y)))+min(0,max(\(x),\(y)))-\(radius)"
      }
      let distance = boundary(0)
      let below = boundary(Double(side) * 0.024)
      let shadow = "\(255 * (layer.shade ?? 0.35))*clip(1-(\(below))/\(pad),0,1)^2"
      let mask =
        "geq=lum='if(gt(\(distance),0),16,lum(X,Y))':cb='if(gt(\(distance),0),128,cb(X,Y))'"
        + ":cr='if(gt(\(distance),0),128,cr(X,Y))':a='max(255*clip(0.5-(\(distance)),0,1),\(shadow))'"
      let circle =
        "crop='min(iw,ih)':'min(iw,ih)',scale=\(side):\(side),setsar=1,format=yuva444p,"
        + "pad=iw+\(2 * pad):ih+\(2 * pad):\(pad):\(pad)," + mask
      let timing = "settb=AVTB,setpts=(PTS-STARTPTS)/\(speed)+\(delay)/TB"
      let travel = layer.travel(in: frameSize)
      func coordinate(_ axis: KeyPath<CGPoint, CGFloat>, _ span: CGFloat) -> String {
        layer.track.ffmpegExpression(
          initial: Double(box.origin[keyPath: axis]) + Double(inset - pad),
          origin: layer.start - start, speed: speed
        ) {
          Double($0[keyPath: axis] * span)
        }
      }
      let blend =
        "overlay=x='\(coordinate(\.x, travel.width))':y='\(coordinate(\.y, travel.height))':eof_action=pass:enable='gte(t,\(delay))*lt(t,\(until))'"
      v = [
        "[0:v]" + v.joined(separator: ",") + "[screen];[1:v]" + circle + "," + timing + "[cam];[screen][cam]"
          + blend
      ]
    }
    if let frame {
      a += ["-i", frame.path]
      let base = layer == nil ? "[0:v]" : ""
      let index = layer == nil ? 1 : 2
      v = [base + v.joined(separator: ",") + "[clip];[clip][\(index):v]overlay=0:0:repeatlast=1"]
    }
    if gif {
      v += [
        "fps=\(fps)",
        "split[g][p];[p]palettegen=stats_mode=diff[pal];[g][pal]paletteuse=dither=bayer",
      ]
    }
    if pointer?.visible == true {
      let index = 1 + (frame == nil ? 0 : 1) + (layer == nil ? 0 : 1)
      a += ["-i", "pointer.png"]
      let graph = v.joined(separator: ",")
      let tail = graph.hasPrefix("[0:v]") ? String(graph.dropFirst(5)) : graph
      v = [
        "[0:v]setpts=PTS-STARTPTS,sendcmd=f=positions.txt[base];[base][\(index):v]overlay@pointer=-200:-200:repeatlast=1,"
          + tail
      ]
    }
    if frame != nil || layer != nil || pointer?.visible == true {
      a += ["-filter_complex", v.joined(separator: ",") + "[render]", "-map", "[render]"]
      if !mute && !gif { a += ["-map", "0:a?"] }
    } else {
      a += ["-vf", v.joined(separator: ",")]
    }
    if gif {
      a += ["-an", "-loop", "0"]
    } else {
      a += [
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "19",
        "-pix_fmt", "yuv420p", "-movflags", "+faststart",
      ]
      a += mute ? ["-an"] : ["-af", "atempo=\(speed)", "-c:a", "aac"]
    }
    return a + ["-t", String((end - start) / speed), output.path]
  }
}

// Express a component as the initial value plus each segment's clamped change.
// Origin is the clip start relative to the trimmed source, before playback speed.
extension KeyframeTrack {
  func ffmpegExpression(
    initial: Double, origin: Double, speed: Double,
    component: (Value) -> Double
  ) -> String {
    var value = String(initial)
    for (a, b) in zip(keys, keys.dropFirst()) {
      let delta = component(b.value) - component(a.value)
      guard delta != 0 else { continue }
      let first = (origin + a.time) / speed
      let last = (origin + b.time) / speed
      let t = "clip((t-(\(first)))/\(last-first),0,1)"
      let weight =
        a.motion == .hold
        ? "gte(t,\(last))"
        : a.motion == .linear ? t : "(\(t)*\(t)*(3-2*\(t)))"
      value += "+(\(delta))*\(weight)"
    }
    return value
  }
}
