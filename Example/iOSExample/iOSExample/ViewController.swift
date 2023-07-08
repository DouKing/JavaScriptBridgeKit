//===----------------------------------------------------------*- swift -*-===//
//
// Created by Yikai Wu on 2023/7/8.
// Copyright © 2023 Yikai Wu. All rights reserved.
//
//===----------------------------------------------------------------------===//

import UIKit

class ViewController: UIViewController {

    override func viewDidLoad() {
        super.viewDidLoad()
        // Do any additional setup after loading the view.
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let webVC = WebViewController()
        self.navigationController?.pushViewController(webVC, animated: true)
    }
}

