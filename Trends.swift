import Foundation
import SwiftUI
import UniformTypeIdentifiers

// No search request contains footage, captions or audio. Only public metadata.
struct TrendEntry:Decodable,Identifiable {
 let id:String
 let title:String
 let url:URL
 let views:Int
 let published:Date
 var platform:String {
  let domain=url.host?.lowercased() ?? ""
  if domain.hasSuffix("tiktok.com"){return "TikTok"}
  if domain.hasSuffix("instagram.com"){return "Instagram"}
  return "YouTube"
 }
 var safe:Bool {
  guard url.scheme=="https",url.port==nil,url.user==nil,url.password==nil,views>=0,
        !title.isEmpty,!id.isEmpty,id.count<130,published<=Date() else{return false}
  let host=url.host?.lowercased() ?? ""
  return ["youtube.com","youtu.be","instagram.com","tiktok.com"].contains{host==$0 || host.hasSuffix("."+$0)}
 }
}

enum TrendAPI {
 struct SearchReply:Decodable{
  struct Row:Decodable{struct Key:Decodable{let videoId:String?};let id:Key}
  let items:[Row]
 }
 struct InfoReply:Decodable{
  struct Row:Decodable{
   struct Snippet:Decodable{let title:String;let publishedAt:Date}
   struct Stats:Decodable{let viewCount:String?}
   struct Duration:Decodable{let duration:String}
   let id:String
   let snippet:Snippet
   let statistics:Stats?
   let contentDetails:Duration
  }
  let items:[Row]
 }
 static func isoDuration(_ s:String)->Int {
  guard s.hasPrefix("PT") else{return 0}
  var n=0,seconds=0
  for c in s.dropFirst(2){
   if let value=c.wholeNumberValue {n=min(20000,n*10+value)}
   else {seconds+=n*(c=="H" ? 3600:c=="M" ? 60:1);n=0}
  }
  return seconds
 }
 static func request<Output:Decodable>(_ type:Output.Type,_ endpoint:String,_ pairs:[String:String],key:String) async throws->Output{
  var parts=URLComponents()
  parts.scheme="https";parts.host="www.googleapis.com";parts.path="/youtube/v3/"+endpoint
  parts.queryItems=pairs.map{URLQueryItem(name:$0.key,value:$0.value)}
  guard let url=parts.url else {throw Issue("Arama hazırlanamadı.")}
  var req=URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:15)
  req.setValue(key,forHTTPHeaderField:"X-Goog-Api-Key")
  let config=URLSessionConfiguration.ephemeral
  config.httpCookieStorage=nil
  let session=URLSession(configuration:config)
  defer{session.finishTasksAndInvalidate()}
  let (body,reply)=try await session.data(for:req)
  guard let http=reply as? HTTPURLResponse,http.statusCode==200 else{throw Issue("YouTube yanıt vermedi. Data API v3 anahtarını ve kotanı kontrol et.")}
  let decoder=JSONDecoder();decoder.dateDecodingStrategy = .iso8601
  return try decoder.decode(Output.self,from:body)
 }
 static func search(_ query:String,key:String)async throws->[TrendEntry]{
  let date=ISO8601DateFormatter().string(from:Date().addingTimeInterval(-7*86400))
  let all=try await request(SearchReply.self,"search",["part":"snippet","type":"video","q":query,"order":"viewCount","maxResults":"35","videoDuration":"short","publishedAfter":date,"safeSearch":"moderate"],key:key)
  let ids=all.items.compactMap{$0.id.videoId}.joined(separator:",")
  if ids.isEmpty{return []}
  let data=try await request(InfoReply.self,"videos",["part":"snippet,statistics,contentDetails","id":ids],key:key)
  return data.items.compactMap{row -> TrendEntry? in
   let d=isoDuration(row.contentDetails.duration)
   guard (1...180).contains(d),let views=Int(row.statistics?.viewCount ?? ""),
         let url=URL(string:"https://www.youtube.com/watch?v="+row.id) else{return nil}
   return TrendEntry(id:row.id,title:row.snippet.title,url:url,views:views,published:row.snippet.publishedAt)
  }
 }
}

struct TrendBrowser:View {
 let onPick:()->Void
 @Environment(\.dismiss) var dismiss
 @State private var query="anime edit"
 @State private var token=""
 @State private var loading=false
 @State private var imported=false
 @State private var message=""
 @State private var hits=[TrendEntry]()
 @State private var stats=[String:Double]()
 @State private var measured=Set<String>()
 @State private var searchTask:Task<Void,Never>?
 var body:some View {
  NavigationStack {
   ScrollView{
    VStack(alignment:.leading,spacing:17){
     Text("Son 7 gün").font(.largeTitle.bold())
     Text("Kısa videoları saatlik izlenme hızına göre sırala. Beğendiğin ve kullanma iznin olan bir videoyu referans olarak seç.").font(.subheadline).foregroundStyle(.secondary)
     HStack{Image(systemName:"magnifyingglass");TextField("Konu",text:$query).submitLabel(.search).onSubmit{run()}}
      .padding().glassEffect(.regular,in:.capsule)
     HStack {
      service("YouTube","https://www.youtube.com/results?search_query=",query+" shorts")
      service("TikTok","https://www.tiktok.com/search?q=",query)
      service("Instagram","https://www.instagram.com/explore/tags/",query.filter{$0.isLetter || $0.isNumber})
     }.font(.caption.bold())
     VStack(alignment:.leading,spacing:10){
      Text("YouTube verileri").font(.headline)
      SecureField("Data API v3 anahtarı",text:$token).textInputAutocapitalization(.never).autocorrectionDisabled().textFieldStyle(.roundedBorder)
      Text("Anahtar yalnızca bu ekranda kalır. İlk ölçümde yayın tarihinden beri ortalama, 5 dakika sonraki sorgularda aradaki artış kullanılır.").font(.caption).foregroundStyle(.secondary)
      HStack{
       Button("Trendleri getir"){run()}.buttonStyle(.glassProminent).disabled(loading||token.isEmpty||query.isEmpty)
       Button("JSON al"){imported=true}.buttonStyle(.glass).disabled(loading)
       if loading{ProgressView()}
      }
     }.padding().glassEffect(.regular,in:.rect(cornerRadius:22))
     if !message.isEmpty {Text(message).font(.callout).foregroundStyle(ice)}
     ForEach(hits){hit in
      Link(destination:hit.url){
       HStack(spacing:10){
        VStack(alignment:.leading,spacing:4){
         Text(hit.title).lineLimit(2).multilineTextAlignment(.leading).font(.subheadline.bold())
         Text(hit.platform+"  •  "+(measured.contains(hit.id) ? "Artış":"Ortalama")).font(.caption).foregroundStyle(.secondary)
        }
        Spacer()
        Text(String(format:"%.0f / sa",stats[hit.id] ?? 0)).font(.caption.monospacedDigit()).foregroundStyle(ice)
        Image(systemName:"arrow.up.right")
       }
      }.foregroundStyle(.white)
      Divider()
     }
     Text("Platform bağlantıları keşif için açılır. Analizde yalnızca seçtiğin dosya kullanılır.").font(.caption).foregroundStyle(.secondary)
     Button(action:onPick){Label("Referans videoyu seç",systemImage:"film.stack").frame(maxWidth:.infinity)}.buttonStyle(.glassProminent)
    }.padding(18)
   }.navigationTitle("Trendler").navigationBarTitleDisplayMode(.inline).toolbar{Button("Bitti"){dismiss()}}
  }.tint(rose).preferredColorScheme(.dark)
  .onDisappear{searchTask?.cancel();token=""}
  .fileImporter(isPresented:$imported,allowedContentTypes:[.json]){result in
   do{
    let url=try result.get()
    let access=url.startAccessingSecurityScopedResource()
    defer{if access{url.stopAccessingSecurityScopedResource()}}
    guard (try url.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0)<=2_000_000 else {throw Issue("En fazla 2 MB veri seç.")}
    let decoder=JSONDecoder();decoder.dateDecodingStrategy = .iso8601
    let data=try decoder.decode([TrendEntry].self,from:Data(contentsOf:url))
    rank(data)
   }catch {message="JSON içinde id, title, url, views ve ISO 8601 biçiminde published alanları bulunmalı."}
  }
 }
 @ViewBuilder func service(_ name:String,_ base:String,_ q:String)->some View{
  let encoded=q.addingPercentEncoding(withAllowedCharacters:.alphanumerics) ?? ""
  if let url=URL(string:base+encoded) {
   Link(name,destination:url).foregroundStyle(.white).padding(11).glassEffect()
  }
 }
 func run(){
  guard !loading,!token.isEmpty,!query.isEmpty else{return}
  loading=true;message=""
  searchTask=Task{@MainActor in
   defer{loading=false}
   do{
    let results=try await TrendAPI.search(query,key:token)
    try Task.checkCancellation()
    rank(results)
   }catch{if !Task.isCancelled{message=error.localizedDescription}}
  }
 }
 func rank(_ entries:[TrendEntry]){
  let now=Date().timeIntervalSince1970,store=UserDefaults.standard
  var old=store.dictionary(forKey:"views.v2") as? [String:[Double]] ?? [:]
  old=old.filter{$0.value.count==2 && now-$0.value[0]<604800}
  measured=[];stats=[:]
  var seen=Set<String>()
  let rows=entries.prefix(350).filter{$0.safe && now-$0.published.timeIntervalSince1970<604800 && seen.insert($0.id).inserted}
  for r in rows {
   let name=r.platform+"-"+r.id
   let saved=old[name]
   if let pair=saved,now-pair[0]>=300,Double(r.views)>=pair[1] {
    measured.insert(r.id)
    stats[r.id]=(Double(r.views)-pair[1])*3600/(now-pair[0])
   } else {
    stats[r.id]=Double(r.views)*3600/max(60,now-r.published.timeIntervalSince1970)
   }
   if saved==nil || measured.contains(r.id) {old[name]=[now,Double(r.views)]}
  }
  if old.count>600 {old=Dictionary(uniqueKeysWithValues:old.sorted{$0.value[0]>$1.value[0]}.prefix(600).map{($0.key,$0.value)})}
  store.set(old,forKey:"views.v2")
  hits=rows.sorted{(stats[$0.id] ?? 0)>(stats[$1.id] ?? 0)}
  message=hits.isEmpty ? "Son yedi gün için sonuç yok.":"\(hits.count) video"
 }
}
