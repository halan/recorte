import MacAdapters
import Testing

@Test func collectionOnlyRetainsValidWebAddresses() {
  let url = "https://example.org/search?q=test#section"
  #expect(webAddress(url) == url)
  #expect(webAddress("http://example.org") != nil)
  #expect(webAddress(nil) == nil)
  for bad in [
    "file:///tmp/image.png", "https://user:pass@example.org/", "https://",
    "https://example.org/a b", url + String(repeating: "x", count: 8192),
  ] {
    #expect(webAddress(bad) == nil)
  }
}
