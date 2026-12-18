// Display name from the HR row: "First Last", trimmed
[source.firstName, source.lastName].findAll { it }.join(" ").trim()
