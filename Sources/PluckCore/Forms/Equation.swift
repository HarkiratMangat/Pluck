import Foundation

/// An equation that was read as LaTeX, understood well enough to be written for Word and as plain text. Nil when there is something in it that isn't known.
public struct Equation {
    private indirect enum Node {
        case name(String), number(String), sign(String), words(String), space
        case row([Node]), fraction(Node, Node, hasLine: Bool), root(Node, Node?)
        case scripts(Node, below: Node?, above: Node?), over(Node, String, isBelow: Bool), fenced(String, Node, String), grid([[Node]])
    }
    private let whole: Node

    public init?(_ latex: String) {
        var reader = Reader(latex)
        guard let all = try? reader.row(until: []), reader.isDone, !all.isEmpty else { return nil }
        whole = .row(all)
    }

    // MARK: Reading

    private struct Unknown: Error {}
    private struct Reader {
        private let signs: [String]
        private var at = 0
        init(_ latex: String) { signs = latex.matches(of: #/\\[a-zA-Z]+\*?|\\.|\s+|[^\s]/#).map { String(latex[$0.range]) } }
        var isDone: Bool { at >= signs.count }

        private mutating func skip() { while at < signs.count, signs[at].first!.isWhitespace { at += 1 } }
        private mutating func peek() -> String? { skip(); return at < signs.count ? signs[at] : nil }
        private mutating func next() throws -> String { guard let s = peek() else { throw Unknown() }; at += 1; return s }
        private mutating func take(_ s: String) -> Bool { if peek() == s { at += 1; return true }; return false }

        /// What stands between two braces, as it is.
        private mutating func raw() throws -> String {
            guard take("{") else { return try next() }
            var depth = 1, out = ""
            while at < signs.count { let s = signs[at]; at += 1; if s == "{" { depth += 1 } else if s == "}" { depth -= 1; if depth == 0 { return out } }; out += s.first!.isWhitespace ? " " : s }
            throw Unknown()
        }
        private mutating func argument() throws -> Node {
            if take("{") { let r = try row(until: ["}"]); _ = try next(); return one(r) }
            return try atom()
        }
        private func one(_ r: [Node]) -> Node { r.count == 1 ? r[0] : .row(r) }

        mutating func row(until ends: Set<String>) throws -> [Node] {
            var all: [Node] = []
            while let s = peek(), !ends.contains(s) {
                if s == "}" || s == "&" || s == #"\\"# || s == #"\right"# || s == #"\end"# { if ends.isEmpty { throw Unknown() }; break }
                if s == "^" || s == "_" || s == "'" { all.append(try scripts(of: all.popLast() ?? .row([]))); continue }
                all.append(try atom())
            }
            return all
        }
        private mutating func scripts(of base: Node) throws -> Node {
            var below: Node?, above: [Node] = []
            while true {
                if take("_") { guard below == nil else { throw Unknown() }; below = try argument() }
                else if take("^") { above.append(try argument()) }
                else if take("'") { above.append(.sign("′")) }
                else { break }
            }
            return .scripts(base, below: below, above: above.isEmpty ? nil : one(above))
        }

        private mutating func atom() throws -> Node {
            let s = try next()
            if s == "{" { let r = try row(until: ["}"]); _ = try next(); return one(r) }
            if s.first!.isNumber {
                var n = s
                while at < signs.count, signs[at].first!.isNumber || signs[at] == "." && at + 1 < signs.count && signs[at + 1].first!.isNumber { n += signs[at]; at += 1 }
                return .number(n)
            }
            guard s.hasPrefix("\\"), s.count > 1 else { return s.first!.isLetter ? .name(s) : .sign(["-": "−", "*": "∗", "~": " "][s] ?? s) }
            let name = String(s.dropFirst())
            if let g = Self.letters[name] { return .name(g) }
            if let o = Self.signs[name] { return .sign(o) }
            if let m = Self.marks[name] { return .over(try argument(), m.0, isBelow: m.1) }
            switch name {
            case "frac", "dfrac", "tfrac", "cfrac": return .fraction(try argument(), try argument(), hasLine: true)
            case "binom", "dbinom", "tbinom": return .fenced("(", .fraction(try argument(), try argument(), hasLine: false), ")")
            case "sqrt":
                var degree: Node?
                if take("[") { degree = one(try row(until: ["]"])); _ = try next() }
                return .root(try argument(), degree)
            case "text", "textrm", "textbf", "textit", "mbox", "hbox", "textnormal": return .words(try raw())
            case "mathrm", "operatorname", "operatorname*", "rm":
                let r = try raw().replacingOccurrences(of: #"\\[,;: !]|~"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
                guard !r.contains("\\"), !r.contains("{") else { throw Unknown() }
                return .words(r)
            case "mathbb", "mathcal", "mathscr", "mathfrak", "mathbf", "boldsymbol", "bm", "mathit", "mathsf", "mathtt", "pmb":
                guard let first = name == "mathbb" ? 0x1D538 : ["mathcal", "mathscr"].contains(name) ? 0x1D49C : name == "mathfrak" ? 0x1D504 : nil else { return try argument() }
                let r = try raw()
                return .name(String(r.map { c in Self.odd["\(name == "mathscr" ? "mathcal" : name)\(c)"] ?? (c.isASCII && c.isUppercase ? Character(UnicodeScalar(UInt32(first) + c.unicodeScalars.first!.value - 65)!) : c) }))
            case "left":
                let open = try fence(), inner = try row(until: [#"\right"#])
                guard take(#"\right"#) else { throw Unknown() }
                return .fenced(open, one(inner), try fence())
            case "big", "Big", "bigg", "Bigg", "bigl", "bigr", "Bigl", "Bigr", "biggl", "biggr", "middle": return .sign(try fence())
            case "overset", "stackrel": let top = try argument(); return .scripts(.over(try argument(), "", isBelow: false), below: nil, above: top)
            case "underset": let low = try argument(); return .scripts(.over(try argument(), "", isBelow: true), below: low, above: nil)
            case "begin": return try grid()
            case "quad", "qquad", ",", ";", ":", " ", ">", "enspace", "thinspace": return .space
            case "!", "displaystyle", "textstyle", "scriptstyle", "limits", "nolimits", "nonumber", "notag", "hfill": return .row([])
            case "not": let n = try atom(); if case .sign(let o) = n { return .sign(["=": "≠", "∈": "∉", "⊂": "⊄", "≡": "≢", "∼": "≁", "∣": "∤"][o] ?? o + "\u{338}") }; throw Unknown()
            case "{", "}", "%", "$", "&", "#", "_": return .sign(name)
            case "|": return .sign("‖")
            default:
                if Self.functions.contains(name) { return .words(name) }
                throw Unknown()
            }
        }
        private mutating func fence() throws -> String {
            let s = try next()
            guard s != "." else { return "" }
            return s.count == 1 ? s : try { guard let o = s == #"\{"# ? "{" : s == #"\}"# ? "}" : s == #"\|"# ? "‖" : Self.signs[String(s.dropFirst())] else { throw Unknown() }; return o }()
        }
        private mutating func grid() throws -> Node {
            let name = try raw()
            guard let fences = ["matrix": ("", ""), "pmatrix": ("(", ")"), "bmatrix": ("[", "]"), "vmatrix": ("|", "|"), "Vmatrix": ("‖", "‖"), "Bmatrix": ("{", "}"), "cases": ("{", ""), "array": ("", ""), "aligned": ("", ""), "align": ("", ""), "align*": ("", ""), "split": ("", ""), "gathered": ("", ""), "smallmatrix": ("", "")][name] else { throw Unknown() }
            if name == "array" { _ = try raw() }
            var rows: [[Node]] = [[]]
            while true {
                rows[rows.count - 1].append(one(try row(until: ["&", #"\\"#, #"\end"#])))
                switch try next() {
                case "&": continue
                case #"\\"#: rows.append([])
                case #"\end"#:
                    guard try raw() == name else { throw Unknown() }
                    if let end = rows.last, end.count == 1, case .row(let r) = end[0], r.isEmpty { rows.removeLast() }
                    return fences == ("", "") ? .grid(rows) : .fenced(fences.0, .grid(rows), fences.1)
                default: throw Unknown()
                }
            }
        }

        static let functions: Set<String> = ["sin", "cos", "tan", "cot", "sec", "csc", "sinh", "cosh", "tanh", "coth", "arcsin", "arccos", "arctan", "log", "ln", "lg", "exp", "lim", "liminf", "limsup", "max", "min", "sup", "inf", "det", "dim", "ker", "deg", "gcd", "hom", "arg", "Pr", "mod", "bmod"]
        private static let odd: [String: Character] = ["mathbbC": "ℂ", "mathbbH": "ℍ", "mathbbN": "ℕ", "mathbbP": "ℙ", "mathbbQ": "ℚ", "mathbbR": "ℝ", "mathbbZ": "ℤ", "mathcalB": "ℬ", "mathcalE": "ℰ", "mathcalF": "ℱ", "mathcalH": "ℋ", "mathcalI": "ℐ", "mathcalL": "ℒ", "mathcalM": "ℳ", "mathcalR": "ℛ", "mathfrakC": "ℭ", "mathfrakH": "ℌ", "mathfrakI": "ℑ", "mathfrakR": "ℜ", "mathfrakZ": "ℨ"]
        private static func pairs(_ s: String) -> [String: String] { Dictionary(uniqueKeysWithValues: s.split(whereSeparator: \.isWhitespace).map { let p = $0.split(separator: "=", maxSplits: 1); return (String(p[0]), String(p[1])) }) }
        private static let letters = pairs("""
            alpha=α beta=β gamma=γ delta=δ epsilon=ϵ varepsilon=ε zeta=ζ eta=η theta=θ vartheta=ϑ iota=ι kappa=κ lambda=λ mu=μ nu=ν xi=ξ pi=π varpi=ϖ rho=ρ varrho=ϱ sigma=σ varsigma=ς tau=τ upsilon=υ phi=ϕ varphi=φ chi=χ psi=ψ omega=ω
            Gamma=Γ Delta=Δ Theta=Θ Lambda=Λ Xi=Ξ Pi=Π Sigma=Σ Upsilon=Υ Phi=Φ Psi=Ψ Omega=Ω ell=ℓ hbar=ℏ imath=ı jmath=ȷ Re=ℜ Im=ℑ aleph=ℵ wp=℘ infty=∞ partial=∂ nabla=∇ emptyset=∅ varnothing=∅ top=⊤ bot=⊥ angle=∠ degree=° ldots=… dots=… cdots=⋯ vdots=⋮ ddots=⋱ prime=′ triangle=△ square=□ star=⋆
            """)
        private static let signs = pairs("""
            pm=± mp=∓ times=× div=÷ cdot=⋅ ast=∗ circ=∘ bullet=∙ oplus=⊕ ominus=⊖ otimes=⊗ odot=⊙ wedge=∧ land=∧ vee=∨ lor=∨ cap=∩ cup=∪ setminus=∖ backslash=∖ neg=¬ lnot=¬ dagger=† ddagger=‡
            le=≤ leq=≤ leqslant=⩽ ge=≥ geq=≥ geqslant=⩾ ne=≠ neq=≠ approx=≈ equiv=≡ sim=∼ simeq=≃ cong=≅ propto=∝ ll=≪ gg=≫ prec=≺ succ=≻ preceq=⪯ succeq=⪰ in=∈ ni=∋ notin=∉ subset=⊂ supset=⊃ subseteq=⊆ supseteq=⊇ subsetneq=⊊ perp=⊥ parallel=∥ mid=∣ vert=| Vert=‖ lvert=| rvert=| lVert=‖ rVert=‖ models=⊨ vdash=⊢ doteq=≐ lesssim=≲ gtrsim=≳ triangleq=≜
            to=→ rightarrow=→ leftarrow=← gets=← leftrightarrow=↔ Rightarrow=⇒ Leftarrow=⇐ Leftrightarrow=⇔ iff=⇔ implies=⟹ mapsto=↦ longrightarrow=⟶ longleftarrow=⟵ Longrightarrow=⟹ longmapsto=⟼ uparrow=↑ downarrow=↓ hookrightarrow=↪ rightharpoonup=⇀ rightleftharpoons=⇌ nearrow=↗ searrow=↘
            sum=∑ prod=∏ coprod=∐ int=∫ iint=∬ iiint=∭ oint=∮ bigcup=⋃ bigcap=⋂ bigoplus=⨁ bigotimes=⨂ bigwedge=⋀ bigvee=⋁ forall=∀ exists=∃ nexists=∄ therefore=∴ because=∵
            langle=⟨ rangle=⟩ lfloor=⌊ rfloor=⌋ lceil=⌈ rceil=⌉ lbrace={ rbrace=} lbrack=[ rbrack=] colon=: sharp=♯
            """)
        private static let marks: [String: (String, Bool)] = ["bar": ("¯", false), "overline": ("¯", false), "hat": ("^", false), "widehat": ("^", false), "tilde": ("~", false), "widetilde": ("~", false), "vec": ("→", false), "overrightarrow": ("→", false), "dot": ("˙", false), "ddot": ("¨", false), "check": ("ˇ", false), "breve": ("˘", false), "acute": ("´", false), "grave": ("`", false), "mathring": ("˚", false), "overbrace": ("⏞", false), "underline": ("_", true), "underbrace": ("⏟", true)]
    }

    // MARK: For Word, PowerPoint and Pages

    public var mathML: String { "<math xmlns=\"http://www.w3.org/1998/Math/MathML\" display=\"block\">\(Self.ml(whole))</math>" }
    private static let large: Set<String> = ["∑", "∏", "∐", "⋃", "⋂", "⨁", "⨂", "⋀", "⋁"], limits: Set<String> = ["lim", "liminf", "limsup", "max", "min", "sup", "inf"]

    private static func ml(_ n: Node) -> String {
        func row(_ n: Node) -> String { if case .row(let r) = n { "<mrow>\(r.map(ml).joined())</mrow>" } else { ml(n) } }
        switch n {
        case .name(let s): return "<mi>\(s.forHTML)</mi>"
        case .number(let s): return "<mn>\(s.forHTML)</mn>"
        case .sign(let s): return s == " " ? "<mspace width=\"0.3em\"/>" : "<mo>\(s.forHTML)</mo>"
        // A single upright letter would be set slanted otherwise.
        case .words(let s): return limits.contains(s) || s.count > 1 && !s.contains(" ") ? "<mi>\(s.forHTML)</mi>" : s.count == 1 ? "<mi mathvariant=\"normal\">\(s.forHTML)</mi>" : "<mtext>\(s.forHTML)</mtext>"
        case .space: return "<mspace width=\"0.3em\"/>"
        case .row(let r): return r.map(ml).joined()
        case .fraction(let a, let b, let hasLine): return "<mfrac\(hasLine ? "" : " linethickness=\"0\"")>\(row(a))\(row(b))</mfrac>"
        case .root(let a, let d): return d.map { "<mroot>\(row(a))\(row($0))</mroot>" } ?? "<msqrt>\(row(a))</msqrt>"
        case .scripts(let base, let low, let high):
            var isOver = false
            switch base {
            case .sign(let s): isOver = large.contains(s)
            case .words(let s): isOver = limits.contains(s)
            case .over: isOver = true
            default: break
            }
            let b: String = if case .over(let inner, "", _) = base { row(inner) } else if case .row(let r) = base, r.isEmpty { "<mi></mi>" } else { row(base) }
            let name = isOver ? ("munder", "mover", "munderover") : ("msub", "msup", "msubsup")
            switch (low, high) {
            case (let l?, let h?): return "<\(name.2)>\(b)\(row(l))\(row(h))</\(name.2)>"
            case (let l?, nil): return "<\(name.0)>\(b)\(row(l))</\(name.0)>"
            case (nil, let h?): return "<\(name.1)>\(b)\(row(h))</\(name.1)>"
            default: return b
            }
        case .over(let a, let mark, let isBelow):
            return mark.isEmpty ? row(a) : isBelow ? "<munder>\(row(a))<mo>\(mark)</mo></munder>" : "<mover accent=\"true\">\(row(a))<mo>\(mark)</mo></mover>"
        case .fenced(let a, let inner, let b):
            func side(_ s: String) -> String { s.isEmpty ? "" : "<mo stretchy=\"true\">\(s.forHTML)</mo>" }
            return "<mrow>\(side(a))\(row(inner))\(side(b))</mrow>"
        case .grid(let rows): return "<mtable>\(rows.map { "<mtr>\($0.map { "<mtd>\(ml($0))</mtd>" }.joined())</mtr>" }.joined())</mtable>"
        }
    }

    // MARK: For everywhere else

    public var plain: String { Self.line(whole).replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces) }
    private static let raised = Dictionary(uniqueKeysWithValues: zip("0123456789+−-=()ni′", "⁰¹²³⁴⁵⁶⁷⁸⁹⁺⁻⁻⁼⁽⁾ⁿⁱ′")), lowered = Dictionary(uniqueKeysWithValues: zip("0123456789+−-=()aeoxijkmnprstuv", "₀₁₂₃₄₅₆₇₈₉₊₋₋₌₍₎ₐₑₒₓᵢⱼₖₘₙₚᵣₛₜᵤᵥ"))
    private static let spaced: Set<String> = Set("=≠<>≤≥⩽⩾≈≡∼≃≅∝≪≫∈∉∋⊂⊃⊆⊇→←↔⇒⇐⇔⟹↦⟶+−±∓×÷∧∨∩∪≜≐∣⊥∥".map(String.init))

    private static func line(_ n: Node) -> String {
        /// In brackets when it is more than one thing.
        func whole(_ n: Node) -> String {
            let s = line(n).trimmingCharacters(in: .whitespaces)
            switch n {
            case .name, .number, .words, .fenced, .scripts, .root: return s
            default: return s.count == 1 || isBracketed(s) ? s : "(\(s))"
            }
        }
        /// Whether its first bracket is closed by its last one.
        func isBracketed(_ s: String) -> Bool {
            guard s.first == "(", s.last == ")" else { return false }
            var depth = 0
            for (i, c) in s.enumerated() { if c == "(" { depth += 1 } else if c == ")" { depth -= 1; if depth == 0 { return i == s.count - 1 } } }
            return false
        }
        func small(_ n: Node, _ letters: [Character: Character], _ mark: String) -> String {
            let s = line(n).filter { $0 != " " }
            return s.allSatisfy({ letters[$0] != nil }) ? String(s.map { letters[$0]! }) : mark + whole(n)
        }
        func isFunction(_ n: Node) -> Bool { if case .words(let s) = n { Reader.functions.contains(s) } else { false } }
        switch n {
        case .name(let s), .number(let s), .words(let s): return s
        case .sign(let s): return s == "," ? ", " : s
        case .space: return " "
        case .row(let r):
            var out = ""
            for (i, n) in r.enumerated() {
                let s = line(n)
                // A sign at the beginning, or after another one, belongs to what follows.
                if case .sign(let o) = n, spaced.contains(o) {
                    let isFirst = out.isEmpty || i > 0 && { if case .sign(let p) = r[i - 1] { spaced.contains(p) || "([{,".contains(p) } else { false } }()
                    out += isFirst ? s : (out.last == " " ? "" : " ") + s + " "
                } else if case .fraction = n, r.count > 1, { func stands(_ k: Int) -> Bool { !r.indices.contains(k) || { if case .sign(let p) = r[k] { spaced.contains(p) || "([{,)]}.".contains(p) } else if case .space = r[k] { true } else { false } }() }; return !(stands(i - 1) && stands(i + 1)) }() { out += "(\(s))" }
                else if isFunction(n), let c = out.last, c.isLetter || c.isNumber { out += " " + s }
                else if i > 0, isFunction(r[i - 1]), let c = s.first, c.isLetter || c.isNumber { out += " " + s }
                // What is raised ends here.
                else if out.dropLast().last == "^", s.first?.isLetter == true { out += " " + s }
                else { out += s }
            }
            return out
        case .fraction(let a, let b, let hasLine): return hasLine ? "\(whole(a)) / \(whole(b))" : "\(line(a)) over \(line(b))"
        case .root(let a, let d): return (d.map { small($0, raised, "") } ?? "") + "√" + whole(a)
        case .scripts(let base, let low, let high):
            let b: String = switch base { case .row(let r) where r.count > 1: whole(base); case .fraction: whole(base); default: line(base) }
            if case .sign("∘")? = high, low == nil { return b + "°" }
            return b + (low.map { small($0, lowered, "_") } ?? "") + (high.map { small($0, raised, "^") } ?? "")
        case .over(let a, let mark, _):
            let s = line(a), joining: [String: String] = ["¯": "\u{304}", "^": "\u{302}", "~": "\u{303}", "→": "\u{20D7}", "˙": "\u{307}", "¨": "\u{308}", "ˇ": "\u{30C}", "_": "\u{332}"]
            return s.count == 1 ? s + (joining[mark] ?? "") : s
        case .fenced(let a, let inner, let b): return a + line(inner).trimmingCharacters(in: .whitespaces) + b
        case .grid(let rows):
            // Where lines are only set below each other, the sign they share begins the second cell.
            return rows.map { $0.map { line($0).trimmingCharacters(in: .whitespaces) }.reduce("") { $0.isEmpty ? $1 : $0 + ($1.first.map { spaced.contains(String($0)) } == true ? " " : ", ") + $1 } }.joined(separator: "; ")
        }
    }
}
