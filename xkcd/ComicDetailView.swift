//
//  ComicDetailView.swift
//  xkcd
//
//  Created by Sylvan Martin on 11/27/25.
//

import SwiftUI
import SwiftData

typealias ComicAndImage = (comic: ComicDetail, image: UIImage?)
typealias TagAndIndex = (tag: ComicTag, index: Int)

struct ComicDetailView: View {
    
    private let maxReloadDepth = 4
    
    private let allTags: [ComicTag]
    
    @State private var tagAndIndex: TagAndIndex
    
    private var tag: ComicTag {
        tagAndIndex.tag
    }
    
    private var index: Int {
        tagAndIndex.index
    }
    
    private var number: Int {
        tag.number
    }
    
    @State private var comicAndImage: ComicAndImage?
    
    @State private var isLoading = false
    @State private var showAltText: Bool = false
    
    init(_ comicTag: ComicTag) {
        let (index, allTags) = ComicManager.getTagContext(forTag: comicTag)
        
        self.allTags = allTags
        
        self._tagAndIndex = State(initialValue: (comicTag, index))
        
        if let existingComic = ComicManager.getComicDetail(forTag: comicTag) {
            _comicAndImage = State(initialValue: (existingComic, UIImage(data: existingComic.imageData)))
        }
    }
    
    var body: some View {
        NavigationView {
            Group {
                if let (comicDetail, possibleImage) = comicAndImage, comicDetail.number == number {
                    if let comicImage = possibleImage {
                        ZoomableComicImage(image: comicImage, imageID: self.number)
                            .sheet(isPresented: $showAltText) {
                                ScrollView {
                                    Text(comicDetail.altText)
                                        .padding()
                                }
                                .presentationDetents([.medium, .large])
                                .presentationDragIndicator(.visible)
                            }
                            .onAppear {
                                tagAndIndex.tag.hasBeenRead = true
                            }
                    } else {
                        Text("No image available for comic \(number)")
                            .onAppear {
                                reloadComic()
                            }
                    }
                } else {
                    ProgressView()
                }
            }
            .toolbar {
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        showAltText = true
                    } label: {
                        Image(systemName: "pointer.arrow.motionlines")
                    }
                }
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        let newIndex = tagAndIndex.index + 1
                        let newTag = allTags[newIndex]
                        
                        self.tagAndIndex = (newTag, newIndex)
                    } label: {
                        Image(systemName: "chevron.up")
                    }
                    .disabled(tagAndIndex.index >= allTags.endIndex - 1)
                }
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        let newIndex = tagAndIndex.index - 1
                        let newTag = allTags[newIndex]
                        
                        self.tagAndIndex = (newTag, newIndex)
                    } label: {
                        Image(systemName: "chevron.down")
                    }
                    .disabled(tagAndIndex.index < 0)
                }
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        
                        let newIndex = allTags.indices.randomElement()!
                        let newTag = allTags[newIndex]
                        
                        self.tagAndIndex = (newTag, newIndex)
                    } label: {
                        Image(systemName: "shuffle")
                    }
                    .disabled(allTags.isEmpty) // should never happen if we are in this view
                }
            }
            
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if let url = URL(string: "https://www.explainxkcd.com/" + String(tagAndIndex.tag.number)) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Image(systemName: "questionmark.circle")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(
                    item: URL(string: "https://xkcd.com/\(number)")!,
                    message: Text("Check this shit out"),
                )
            }
        }
        .navigationTitle("\(number). " + tagAndIndex.tag.name)
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: number, initial: true) {
            reloadComic()
        }
    }
    
    private func reloadComic(depth: Int = 0, forceDownload: Bool = false) {
        
        let requestedTag = tag
        let requestedNumber = requestedTag.number
        
        if depth >= maxReloadDepth {
            return
        }
        
        self.showAltText = false
        
        print("Reloading")
        
        if !forceDownload, let existingComic = ComicManager.getComicDetail(forTag: requestedTag) {
            self.comicAndImage = (existingComic, UIImage(data: existingComic.imageData))
            
            if self.comicAndImage?.image == nil {
                reloadComic(depth: depth + 1, forceDownload: true)
            }
            
            return
        }
        
        Task {
            print("Entering task")
            await ComicManager.retrieve(number: requestedTag.number, shouldDownload: true) { result in
                switch result {
                case .failure:
                    print("Failure downloading \(requestedNumber)")
                case .failureDownloadingImage:
                    print("Failure downloading image for \(requestedNumber)")
                case .succes(let comicDetail):
                    
                    // Only update the screen if the user has not already moved on
                    guard self.number == requestedNumber else {
                        return
                    }
                    
                    let image = UIImage(data: comicDetail.imageData)
                    
                    self.comicAndImage = (comicDetail, image)
                    
                    if image == nil {
                        reloadComic(depth: depth + 1, forceDownload: true)
                    }
                }
            }
        }
    }
    
}
