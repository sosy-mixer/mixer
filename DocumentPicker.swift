import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct DocumentRequest:Identifiable {
    let id=UUID()
    let intent:Intent
}
extension Studio {
    func browse(_ intent:Intent) {
        guard busy==nil,documentRequest==nil else{return}
        player.pause()
        documentRequest=DocumentRequest(intent:intent)
    }
}

// A single presenter for the currently visible sheet, kept alive across view updates.
// Ask Files for a local copy. Check actual AV tracks after selection, not the
// sometimes inaccurate type identifier reported by cloud document providers.
struct DocumentScope:ViewModifier {
    @EnvironmentObject var s:Studio
    var root=false
    func body(content:Content)->some View {
        let request=Binding<DocumentRequest?>(get:{(s.tray==nil)==root ? s.documentRequest:nil},set:{value in
            if (s.tray==nil)==root {s.documentRequest=value}
        })
        return content.sheet(item:request){request in
            SourcePicker(multiple:request.intent.multiple){urls in
                if let other=s.documentRequest,other.id != request.id {return}
                s.documentRequest=nil
                if !urls.isEmpty {s.loadURLs(urls,intent:request.intent)}
            }.ignoresSafeArea()
        }
    }
}
struct SourcePicker:UIViewControllerRepresentable {
    let multiple:Bool
    let complete:([URL])->Void
    @MainActor final class Delegate:NSObject,UIDocumentPickerDelegate {
        var finish:(([URL])->Void)?
        init(_ done:@escaping ([URL])->Void){finish=done}
        func documentPicker(_ controller:UIDocumentPickerViewController,didPickDocumentsAt urls:[URL]) {
            let action=finish;finish=nil;action?(urls)
        }
        func documentPickerWasCancelled(_ controller:UIDocumentPickerViewController){
            let action=finish;finish=nil;action?([])
        }
    }
    func makeCoordinator()->Delegate{Delegate(complete)}
    func makeUIViewController(context:Context)->UIDocumentPickerViewController {
        let picker=UIDocumentPickerViewController(forOpeningContentTypes:[.item],asCopy:true)
        picker.delegate=context.coordinator
        picker.allowsMultipleSelection=multiple
        picker.shouldShowFileExtensions=true
        return picker
    }
    func updateUIViewController(_ picker:UIDocumentPickerViewController,context:Context){}
}
