import Foundation

/// プログラムでリアルなピストル音・カウントダウンビープ・ゴールチャイムのWAVデータを生成するユーティリティ
enum PistolSoundGenerator {
    static let sampleRate: Int = 44_100

    /// スターターピストルの「パーン！」音（WAVデータ）を生成する
    static func generatePistolCrackWAV(durationSeconds: Double = 0.65) -> Data {
        let totalSamples = Int(Double(sampleRate) * durationSeconds)
        var pcm = [Int16](repeating: 0, count: totalSamples)

        // 再現性のある擬似乱数（LCG）でホワイトノイズを生成し、鋭いアタック＋指数減衰＋低域パンチを合成
        var seed: UInt64 = 0x5EED_CAFE_BABE_1234
        for i in 0..<totalSamples {
            let t = Double(i) / Double(sampleRate)
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let normalizedNoise = Double(Int32(truncatingIfNeeded: seed >> 33)) / Double(Int32.max)

            // 初期5msの超鋭い衝撃波 + 残響の指数減衰
            let crackEnvelope = exp(-t * 38.0)
            let tailEnvelope = 0.35 * exp(-t * 8.5)
            let lowPunch = sin(2.0 * .pi * 145.0 * t) * exp(-t * 24.0) * 0.65

            let raw = (normalizedNoise * (crackEnvelope + tailEnvelope) + lowPunch) * 0.92
            let clamped = max(-1.0, min(1.0, raw))
            pcm[i] = Int16(clamped * Double(Int16.max))
        }

        return encodeWAV(pcmSamples: pcm, sampleRate: sampleRate)
    }

    /// カウントダウン用の短いビープ音（WAVデータ）を生成する
    static func generateBeepWAV(frequency: Double = 880.0, durationSeconds: Double = 0.12) -> Data {
        let totalSamples = Int(Double(sampleRate) * durationSeconds)
        var pcm = [Int16](repeating: 0, count: totalSamples)

        for i in 0..<totalSamples {
            let t = Double(i) / Double(sampleRate)
            let fadeIn = min(1.0, t / 0.008)
            let fadeOut = min(1.0, max(0.0, (durationSeconds - t) / 0.02))
            let wave = sin(2.0 * .pi * frequency * t) * fadeIn * fadeOut * 0.5
            pcm[i] = Int16(max(-1.0, min(1.0, wave)) * Double(Int16.max))
        }

        return encodeWAV(pcmSamples: pcm, sampleRate: sampleRate)
    }

    /// ゴール到達時の明るい2音チャイム（WAVデータ）を生成する
    static func generateGoalChimeWAV() -> Data {
        let durationSeconds = 0.55
        let totalSamples = Int(Double(sampleRate) * durationSeconds)
        var pcm = [Int16](repeating: 0, count: totalSamples)

        for i in 0..<totalSamples {
            let t = Double(i) / Double(sampleRate)
            let note1 = sin(2.0 * .pi * 1046.50 * t) * exp(-t * 8.0) * 0.45 // C6
            let note2Start = max(0.0, t - 0.11)
            let note2 = t >= 0.11 ? sin(2.0 * .pi * 1318.51 * note2Start) * exp(-note2Start * 6.5) * 0.5 : 0.0 // E6
            let clamped = max(-1.0, min(1.0, note1 + note2))
            pcm[i] = Int16(clamped * Double(Int16.max))
        }

        return encodeWAV(pcmSamples: pcm, sampleRate: sampleRate)
    }

    /// 16-bit モノラル PCM データを標準 WAV フォーマットへエンコードする
    static func encodeWAV(pcmSamples: [Int16], sampleRate: Int) -> Data {
        let dataSize = pcmSamples.count * MemoryLayout<Int16>.size
        let chunkSize = 36 + dataSize

        var data = Data(capacity: 44 + dataSize)
        data.append(contentsOf: "RIFF".utf8)
        data.appendLittleEndian(UInt32(chunkSize))
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        data.appendLittleEndian(UInt32(16)) // Subchunk1Size (PCM)
        data.appendLittleEndian(UInt16(1))  // AudioFormat (PCM)
        data.appendLittleEndian(UInt16(1))  // NumChannels (Mono)
        data.appendLittleEndian(UInt32(sampleRate))
        data.appendLittleEndian(UInt32(sampleRate * 2)) // ByteRate
        data.appendLittleEndian(UInt16(2))  // BlockAlign
        data.appendLittleEndian(UInt16(16)) // BitsPerSample
        data.append(contentsOf: "data".utf8)
        data.appendLittleEndian(UInt32(dataSize))

        pcmSamples.withUnsafeBufferPointer { buffer in
            if let baseAddress = buffer.baseAddress {
                data.append(UnsafeBufferPointer(start: UnsafeRawPointer(baseAddress).assumingMemoryBound(to: UInt8.self), count: dataSize))
            }
        }
        return data
    }
}

private extension Data {
    mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { bytes in
            append(contentsOf: bytes)
        }
    }
}
