/// Exact finite font recipe membership of the W24 source registry, separate from the global immutable recipe table.
/// The selected source registry contains all6635 global IDs except these24
/// superseded pre-dotless recipes; no cmap or physical face lookup activates it.
extension W24Contract {
    private static let excludedFontRecipeIDs: Set<String> = [
        "e09-font-00f3aac1df93605a27d60227",
        "e09-font-1d6c4f19460ca3faaa04e91a",
        "e09-font-2cdb811c7be15281f8440c0c",
        "e09-font-2ecbcce50769c166f4e4c184",
        "e09-font-308775a4a6328701b55a04f5",
        "e09-font-3fc52029f9b7544220e0cd5e",
        "e09-font-40a0c4a38fd10f6126f047c2",
        "e09-font-5d0d57088ce38fd21edf826f",
        "e09-font-6302ceab0cb265e62c80e6c3",
        "e09-font-695a8f33cfb53a46f0d9b922",
        "e09-font-86d47877b4164d3bfa655290",
        "e09-font-8ff7d3daf17d1e53400fe966",
        "e09-font-92e506af7248e6de05f73461",
        "e09-font-9b1548e0cef1e0d6d5b07ea5",
        "e09-font-aa7b01672a25ac9f01225998",
        "e09-font-b11f1dd450a7ae2a26714229",
        "e09-font-b44241d846049664c3adaf1e",
        "e09-font-b4cd81aaaa3af40f97c26e66",
        "e09-font-b6485ff09a13e3df60e60b62",
        "e09-font-caf4513c18cc1740f0cebc4f",
        "e09-font-dff95a261142e5b471d27ae9",
        "e09-font-e1dc7e1b93877b29bf523d6b",
        "e09-font-e9823391f46c1cdc80b10309",
        "e09-font-ffb28b9a77705faa8c8792ed",
    ]
    package static let selectedFontRecipeIDs: Set<String> = {
        let all = Set(FontStyleContract.recipes.map(\.id))
        guard all.count == 6635, excludedFontRecipeIDs.isSubset(of: all) else { return [] }
        let selected = all.subtracting(excludedFontRecipeIDs)
        return selected.count == 6611 ? selected : []
    }()
    package static func admitsSelectedFontRecipe(_ recipe: FontAtomRecipe) -> Bool {
        selectedFontRecipeIDs.contains(recipe.id) && FontStyleContract.admits(recipe)
    }
}
