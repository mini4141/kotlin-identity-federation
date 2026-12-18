package dev.alvie.idhub

import jakarta.servlet.http.HttpServletRequest
import org.springframework.http.MediaType
import org.springframework.security.web.csrf.CsrfToken
import org.springframework.web.bind.annotation.GetMapping
import org.springframework.web.bind.annotation.RestController
import org.springframework.web.util.HtmlUtils.htmlEscape

/** Hub sign-in: a password form bound to OpenDJ, or SAML 2.0 at OpenAM. */
@RestController
class LoginPage {
    @GetMapping("/login", produces = [MediaType.TEXT_HTML_VALUE])
    fun login(request: HttpServletRequest): String {
        val csrf = request.getAttribute(CsrfToken::class.java.name) as CsrfToken
        val error = if (request.getParameter("error") != null) "<p class=\"error\">Sign-in failed.</p>" else ""
        return """
            <!doctype html><html><head><title>Identity hub - sign in</title><style>
            body{font-family:system-ui,sans-serif;background:#f5f7fa;display:flex;justify-content:center;padding-top:6rem;color:#1f2933}
            main{background:#fff;padding:2rem 2.5rem;border-radius:.5rem;box-shadow:0 2px 8px #0002;width:22rem}
            label,input,button,a.saml{display:block;width:100%;box-sizing:border-box;margin:.4rem 0}
            input{padding:.5rem;border:1px solid #cbd2d9;border-radius:.3rem}
            button,a.saml{padding:.6rem;border:0;border-radius:.3rem;background:#2680c2;color:#fff;font-size:1rem;text-align:center;text-decoration:none}
            a.saml{background:#3e4c59} .or{text-align:center;color:#7b8794;margin:1rem 0} .error{color:#ba2525}
            </style></head><body><main>
            <h1>Identity hub</h1>$error
            <form method="post" action="/login">
              <label for="username">Username</label><input id="username" name="username" autocomplete="username">
              <label for="password">Password</label><input id="password" name="password" type="password" autocomplete="current-password">
              <input type="hidden" name="${htmlEscape(csrf.parameterName)}" value="${htmlEscape(csrf.token)}">
              <button type="submit">Sign in</button>
            </form>
            <div class="or">or</div>
            <a class="saml" href="/saml2/authenticate/openam">Sign in with OpenAM (SAML 2.0)</a>
            </main></body></html>
        """.trimIndent()
    }
}
