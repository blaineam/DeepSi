//
//  UIApplication+Ext.swift
//  Deepsi
//
//  Created by blaine on 5/21/23.
//

import SwiftUI

extension UIApplication {
    var mainWindow: UIWindow? {
        return UIApplication
            .shared
            .connectedScenes
            .flatMap { ($0 as? UIWindowScene)?.windows ?? [] }
            .last { $0.isKeyWindow }
    }
}
