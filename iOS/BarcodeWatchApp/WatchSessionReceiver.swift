//
//  BarcodeWatchApp/WatchSessionReceiver.swift
//
//  Created by Ed Danley on 4/24/26.
//


import Foundation
import WatchConnectivity
import SwiftUI
import Combine
import UIKit

final class WatchSessionReceiver: NSObject, WCSessionDelegate, ObservableObject {

    private struct CachedBarcode: Codable {
        let clientId: String
        let imageData: Data
    }

    static let shared = WatchSessionReceiver()   // Singleton instance

    @Published var latestBarcodeImage: UIImage?
    @Published var clientId: String = ""

    private let session = WCSession.isSupported() ? WCSession.default : nil
    private let cachedBarcodeFileName = "cached_barcode_payload.plist"

    override private init() {
        super.init()
        loadCachedBarcode()
        session?.delegate = self
        session?.activate()
    } // init

    private func cachedBarcodeURL() -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(cachedBarcodeFileName)
    }

    private func loadCachedBarcode() {
        guard let data = try? Data(contentsOf: cachedBarcodeURL()),
              let cached = try? PropertyListDecoder().decode(CachedBarcode.self, from: data),
              let image = UIImage(data: cached.imageData) else { return }
        clientId = cached.clientId
        latestBarcodeImage = image
    }

    private func storeBarcode(imageData: Data, clientId: String) {
        guard UIImage(data: imageData) != nil else { return }
        let cached = CachedBarcode(clientId: clientId, imageData: imageData)
        guard let encoded = try? PropertyListEncoder().encode(cached) else { return }
        do {
            try encoded.write(to: cachedBarcodeURL(), options: .atomic)
        } catch {
            print("Watch: Failed saving barcode cache: \(error)")
            return
        }

        DispatchQueue.main.async {
            self.latestBarcodeImage = UIImage(data: imageData)
            self.clientId = clientId
        }
    } // storeBarcode

    // MARK: - File transfer (PNG + clientId)
    func session(_ session: WCSession, didReceive file: WCSessionFile) {
        print("Watch: didReceive file with metadata = \(file.metadata ?? [:])")
        if let t = file.metadata?["type"] as? String, t != "barcode" {
            print("Watch: Ignoring file, type=\(t)")
            return
        } // if

        guard let data = try? Data(contentsOf: file.fileURL) else {
            print("Watch: Failed reading barcode file")
            return
        }
        print("Watch: file size = \(data.count) bytes")
        guard UIImage(data: data) != nil else {
            print("Watch: Could not make UIImage from data")
            return
        }

        if let cid = file.metadata?["clientId"] as? String {
            storeBarcode(imageData: data, clientId: cid)
        } // if
    } // session didReceive file

    // MARK: - Text-only message
    func session(_ session: WCSession, didReceiveMessage message: [String : Any]) {
        // ID-only messages cannot replace the cached image/ID pair.
    } // session didReceiveMessage

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String : Any]) {
        // ID-only context updates cannot replace the cached image/ID pair.
    } // session didReceiveApplicationContext

    // MARK: - Activation
    func session(
        _ session: WCSession,
        activationDidCompleteWith state: WCSessionActivationState,
        error: Error?
    ) {
        if let error {
            print("Watch WC activation error: \(error)")
            return
        } // if

        // Wait for the paired image and ID file transfer before changing cached state.
    } // session activationDidCompleteWith
} // WatchSessionReceiver
