// Mail from HR when present, else <uid>@example.test, always lower case
(source.email ?: source.uid + "@example.test").toLowerCase()
