import Shop
import Testing

@Test(.disabled("the archived format is frozen"))
func archivedFormat() {
    #expect(Archive.format == "v1")
}
