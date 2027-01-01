import AVFoundation
import Foundation

final class ArchiveResourceLoader: NSObject, AVAssetResourceLoaderDelegate {
    private let jobID: String
    private let videoBytes: Int
    private let archive: PiArchiveClient
    private let session: URLSession

    init(jobID: String, videoBytes: Int, archive: PiArchiveClient, session: URLSession = .shared) {
        self.jobID = jobID
        self.videoBytes = videoBytes
        self.archive = archive
        self.session = session
    }

    func resourceLoader(
        _ resourceLoader: AVAssetResourceLoader,
        shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest
    ) -> Bool {
        Task {
            await fulfill(loadingRequest)
        }
        return true
    }

    private func fulfill(_ loadingRequest: AVAssetResourceLoadingRequest) async {
        do {
            if let info = loadingRequest.contentInformationRequest {
                info.contentType = "public.mpeg-4"
                info.contentLength = Int64(videoBytes)
                info.isByteRangeAccessSupported = true
            }
            guard let dataRequest = loadingRequest.dataRequest else {
                loadingRequest.finishLoading()
                return
            }
            var offset = Int(dataRequest.currentOffset)
            let end = dataRequest.requestsAllDataToEndOfResource
                ? videoBytes - 1
                : Int(dataRequest.requestedOffset + Int64(dataRequest.requestedLength) - 1)
            while offset <= end {
                let chunkEnd = min(end, offset + (2 * 1024 * 1024) - 1)
                let request = try await archive.videoRequest(jobID: jobID, start: offset, end: chunkEnd)
                let (data, response) = try await session.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                guard status == 200 || status == 206, !data.isEmpty else {
                    throw FroschError.archive("Archivvideo konnte nicht geladen werden")
                }
                dataRequest.respond(with: data)
                offset += data.count
            }
            loadingRequest.finishLoading()
        } catch {
            loadingRequest.finishLoading(with: error)
            DiagnosticRingBuffer.shared.record(category: "player", message: "Archivwiedergabe fehlgeschlagen")
        }
    }
}
