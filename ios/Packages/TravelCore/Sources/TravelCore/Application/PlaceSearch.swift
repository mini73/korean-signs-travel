import Foundation

public enum PlaceSearchError:Error,Sendable,Equatable {
    case emptyQuery,offline,timedOut,rateLimited,unauthorized,unavailable,invalidResponse,staleSelection
}
/// Ephemeral provider results, not an offline record or permission to persist provider data.
public struct PlaceSearchResult:Sendable,Equatable {
    public let id:String
    public let name:String
    public let address:String
    public init(id:String,name:String,address:String) {self.id=id;self.name=name;self.address=address}
}
public protocol PlaceSearching:Sendable {
    func search(query:String) async throws -> [PlaceSearchResult]
}
public struct PlaceSearchSession:Sendable {
    public enum Phase:Sendable,Equatable {case idle,loading,results,failed(PlaceSearchError)}
    public private(set) var phase:Phase = .idle
    public private(set) var query=""
    public private(set) var results:[PlaceSearchResult]=[]
    private var requestID:UUID?
    private var editorID:UUID?
    public init() {}
    // Callers issue a fresh request ID for each search, including retries.
    public mutating func begin(id:UUID,editorID:UUID,query:String) throws {
        cancel()
        let text=query.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !text.isEmpty else {throw PlaceSearchError.emptyQuery}
        self.query=text;requestID=id;self.editorID=editorID;phase = .loading
    }
    public mutating func cancel() {
        requestID=nil;editorID=nil;query="";results=[];phase = .idle
    }
    public mutating func receive(id:UUID,editorID:UUID,result:Result<[PlaceSearchResult],PlaceSearchError>) {
        guard requestID==id,self.editorID==editorID,phase == .loading else {return}
        switch result {
        case .failure(let error):phase = .failed(error)
        case .success(let values):
            guard values.allSatisfy({!$0.id.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && !$0.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}),Set(values.map(\.id)).count==values.count else {phase = .failed(.invalidResponse);return}
            results=values;phase = .results
        }
    }
    public func select(id:String,requestID:UUID,editorID:UUID) throws -> PlaceSearchResult {
        guard phase == .results,self.requestID==requestID,self.editorID==editorID,let result=results.first(where:{$0.id==id}) else {throw PlaceSearchError.staleSelection}
        return result
    }
}
