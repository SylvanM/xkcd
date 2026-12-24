//
//  ComicManager.swift
//  xkcd
//
//  Created by Sylvan Martin on 10/9/25.
//

import Foundation
import SwiftUI
import SwiftData

class ComicManager {

    // MARK: Errors
    
    enum ComicFetchResult: Error {
        case success([Int])
        case unableToFetch
        case malformedResponse(String)
    }
    
    enum ComicDetailFetchResult {
        case succes(ComicDetail)
        case failureDownloadingImage
        case failure
    }
    
    enum ComicImageFetchResult {
        case success(Data)
        case failure
    }
    
    // MARK: Properties
    
    static let shared = ComicManager()
    static var model: BackgroundModelActor {
        shared.backgroundModelActor!
    }
    
    private var backgroundModelActor: BackgroundModelActor?
    private var container: ModelContainer?
    
    static let xkcdURL = URL(string: "https://xkcd.com/")!
    static let requestSuffix = "info.0.json"
    
    static var witnessedComicsURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("witnessed.plist")
    }
    
    // MARK: Initializers
    
    private init() {
        // Just to create a singleton instance
    }
    
    
    
    // Call this function right after the ModelContainer is ready
    func initializeActor(container: ModelContainer) {
        self.container = container
        // Instantiate the actor in a detached Task at startup
        Task { @MainActor in
            self.backgroundModelActor = BackgroundModelActor(modelContainer: container)
            print("BackgroundDataActor initialized at app startup.")
        }
    }
    
    // MARK: Server Methods
    
    /// Saves all new unseen tags
    class func refresh(reportTotal: ((Int) -> ())? = nil, addOne: (() -> ())? = nil, completion: (() -> ())? = nil, errorCompletion: (() -> ())? = nil) async {
        await getUnseenTags { tagFetchResult in
            switch tagFetchResult {
            case .success(let numbers):
                
                reportTotal?(numbers.count)
                
                print("Downloading \(numbers)")
                
                Task {
                    await withTaskGroup { group in
                        for number in numbers {
                            group.addTask {
                                await ComicManager.downloadTagTask(number: number) {
                                    addOne?()
                                }
                            }
                        }
                        
                        print("Queue is done")
                        completion?()
                    }
                }
                
            case .unableToFetch:
                print("Unable to talk to server")
            case .malformedResponse(let string):
                print("Malformed response: \(string)")
            }
        }
    }
    
    /// Returns a list of numbers to record tags for
    class func getUnseenTags(completion: @escaping (ComicFetchResult) -> ()) async {
        
        let requestURL = xkcdURL.appendingPathComponent(requestSuffix)
        
        let task = URLSession.shared.dataTask(with: requestURL) { data, response, error in
            if let data = data {
                
                do {
                    let comicInfo = try JSONSerialization.jsonObject(with: data) as! [String : Any]
                    
                    if let number = comicInfo["num"] as? Int {
                        
                        print("Latest comic is \(number)")
                        
                        // We have the newest number, what was the most recent number we recorded? We should
                        // download all new comics that we haven't seen yet.
                        
                        var toDownload = model.getMissingTags()
                        
                        print("missing tags:")
                        print(toDownload)
                        
                        let lastNumber = model.getLatestComicNumber()
                        
                        if lastNumber < number {
                            toDownload.append(contentsOf: Array((lastNumber + 1)...number))
                        }
                        
                        completion(.success(toDownload))
                        
                    } else {
                        completion(.malformedResponse(String(data: data, encoding: .utf8)!))
                    }
                } catch {
                    completion(.malformedResponse(String(data: data, encoding: .utf8)!))
                }
                
            } else {
                completion(.unableToFetch)
            }
        }
        
        task.resume()
        
    }
    
    class func downloadTagTask(number: Int, completion: @escaping () -> ()) -> URLSessionDataTask {
        let url = xkcdURL.appendingPathComponent(String(number)).appendingPathComponent(requestSuffix)
        
        let task = URLSession.shared.dataTask(with: url) { data, response, error in
            
            // There is a special joke that comic 404 returns a 404 error. We have to handle it differently because of this!
            if number == 404 {
                // Do not save any tags!
                completion()
            } else if let data = data {
                do {
                    let comicInfo = try JSONSerialization.jsonObject(with: data) as! [String : Any]
                    
                    if let name = comicInfo["title"] as? String {
                        let tag = ComicTag(name: name, number: number)
//                        modelContext.insert(tag)
                        ComicManager.shared.backgroundModelActor?.addTag(tag: tag)
                        completion()
                    } else {
                        print("Couldn't find title when trying to download the tag!")
                        completion()
                    }
                    
                } catch {
                    print("Error occurred when readong JSON: \(error)")
                    print("Downloaded JSON string was: \(String(describing: String(data: data, encoding: .utf8)))")
                }
            } else {
                print("Something terrible happened.")
            }
        }
        
        return task

    }
    
    private class func downloadImage(_ imagePath: String, highRes: Bool = true, completion: @escaping (ComicImageFetchResult) -> ()) -> URLSessionDataTask {
        
        // The images that come from the default path are pretty low-res, and not nice to look at.
        // However, xkcd stores higher-res versions for normal website viewing, with a '_2x'
        // appended after the image name. That's what we want!
        var imagePath2x = imagePath
        imagePath2x = imagePath2x.replacingOccurrences(of: ".png", with: "_2x.png")
        
        let pathToUse = highRes ? imagePath2x : imagePath
        
        let imageURL = URL(string: pathToUse)!
        
        return URLSession.shared.dataTask(with: imageURL) { data, response, error in
            if let response = response as? HTTPURLResponse, response.statusCode == 404 {
                // the high-res version doesn't exist, so try again without that!
                let task = downloadImage(imagePath, highRes: false, completion: completion)
                task.resume()
            } else if let imageData = data, imageData.count > 1000 {
                completion(.success(imageData))
            } else {
                print("Full IMAGE response:")
                print("Data: \(data)")
                print("Response: \(response)")
                print("Error: \(error)")
                completion(.failure)
            }
        }
    }
    
    class func retrieve(number: Int, shouldDownload: Bool, completion: @escaping (ComicDetailFetchResult) -> (), highRes: Bool = true) async {
        let url = xkcdURL.appendingPathComponent(String(number)).appendingPathComponent(requestSuffix)
        
        let task = URLSession.shared.dataTask(with: url) { data, response, error in
            
            if let data = data {
                do {
                    let comicInfo = try JSONSerialization.jsonObject(with: data) as! [String : Any]
                    
                    if let imagePath = comicInfo["img"] as? String {
                        
                        let imageDownloadTask = downloadImage(imagePath, highRes: highRes) { result in
                            switch result {
                            case .success(let data):
                                
                                let comic = ComicDetail(
                                    number: comicInfo["num"] as! Int,
                                    name: comicInfo["title"] as! String,
                                    altText: comicInfo["alt"] as! String,
                                    imageData: data
                                )
                                
                                if shouldDownload {
                                    Task {
                                        await ComicManager.model.addComic(comic: comic)
                                    }
                                }
                                
                                completion(.succes(comic))
                            case .failure:
                                print("Unable to download image for comic \(number)")
                                completion(.failure)
                            }
                        }
                        
                        imageDownloadTask.resume()
                        
                    } else {
                        // no image for this comic! Maybe it's one of those special ones,
                        // in which case we only store the tag.
                        completion(.failure)
                    }
                } catch {
                    print("Some error happened \(error)")
                    completion(.failure)
                }
            } else {
                print("Something terrible happened.")
                completion(.failure)
            }
        }
        
        task.resume()
    }
    
    class func downloadAllComics(estimatedTotalAmount: @escaping (Int) -> (), progressUpdated: @escaping (Int, Int) -> (), completion: @escaping () -> (), errorCompletion: @escaping () -> ()) async {
        
        await refresh(errorCompletion:  {
            // great? Now all the tags are downloaded, and we can begin the epic process
            // of downloading EVERYTHING
            
            let allTags = ComicManager.shared.backgroundModelActor!.getAllTags()
            let tagCount = allTags.count
            estimatedTotalAmount(tagCount)
            
            for tag in allTags {
                Task {
                    await retrieve(number: tag.number, shouldDownload: true) { result in
                        progressUpdated(1, 2)
#warning("actually do this")
                    }
                }
            }
        })
    }
    
    // MARK: Local Pass-through Methods
    
    
    class func getTag(after tag: ComicTag) -> ComicTag? {
        ComicManager.shared.backgroundModelActor!.getTag(after: tag)
    }
    
    class func getTag(before tag: ComicTag) -> ComicTag? {
        ComicManager.shared.backgroundModelActor!.getTag(before: tag)
    }
    
    class func getRandomTag(preferUnread: Bool) -> ComicTag {
        ComicManager.shared.backgroundModelActor!.getRandomTag(preferUnread: preferUnread)
    }
    
    class func getComicDetail(forTag tag: ComicTag) -> ComicDetail? {
        ComicManager.shared.backgroundModelActor!.getComicDetail(forTag: tag)
    }
    
    class func getTag(forNumber number: Int) -> ComicTag {
        ComicManager.shared.backgroundModelActor!.getTag(forNumber: number)
    }
    
    class func getTagContext(forTag tag: ComicTag) -> (index: Int, allTags: [ComicTag]) {
        ComicManager.shared.backgroundModelActor!.getTagContext(forTag: tag)
    }

    /// Returns the oldest unread comic, or `nil` if all are read
    class func getOldestUnread() -> ComicTag? {
        ComicManager.shared.backgroundModelActor!.getOldestUnread()
    }
}
