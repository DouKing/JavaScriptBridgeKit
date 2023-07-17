//===----------------------------------------------------------*- swift -*-===//
//
// Created by Yikai Wu on 2023/7/17.
// Copyright © 2023 Yikai Wu. All rights reserved.
//
//===----------------------------------------------------------------------===//

import WebKit
import Combine

class WebViewModel: ObservableObject {
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var isLoading: Bool = false
}
