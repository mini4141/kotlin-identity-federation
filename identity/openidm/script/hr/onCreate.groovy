// New directory entries get the demo initial password from the environment (never stored in the repo)
target.userPassword = System.getenv("HR_INITIAL_PASSWORD")
target.objectClass = ["top", "person", "organizationalPerson", "inetOrgPerson"]
