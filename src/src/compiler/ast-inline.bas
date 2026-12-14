'' Inline la nivel de AST pentru funcțiile mici de tip "expresie"
''
'' O funcție al cărei corp este doar `return <expresie peste parametri>` (getteri, Dot,
'' LengthSq, comparații) e capturată ca șablon la astProcEnd(), înainte ca corpul și
'' simbolurile ei locale să fie șterse de flush. Apelurile directe care urmează în același
'' modul sunt înlocuite în astUpdate() cu o clonă a șablonului, în care fiecare parametru
'' devine expresia argumentului. Optimizatorul existent rulează după, așa că
'' DEREF(ADDROF(x)) se pliază în x și nu rămâne nicio indirectare.
''
'' Pass-ul e comun tuturor backend-urilor; câștigul real e pe -gen gas64 / gas, care nu au
'' optimizator propriu (gcc -O2 inlinează oricum). Vezi docs/inline/inline.txt.

#include once "fb.bi"
#include once "fbint.bi"
#include once "ast.bi"

'' cel mult atâtea noduri în expresia unei funcții inlinabile (limitează umflarea codului)
const INLINE_MAXNODES = 64

'' un argument folosit de mai multe ori în corp, mai mare de atât, se evaluează o singură
'' dată, într-un temporar
const INLINE_MAXARGNODES = 8

function astInlineIsEnabled( ) as integer
	select case( env.clopt.inlining )
	case FB_INLINE_ON
		return TRUE
	case FB_INLINE_OFF
		return FALSE
	end select

	'' AUTO: debugger-ul și -profile trebuie să vadă apelurile reale
	if( env.clopt.debuginfo ) then
		return FALSE
	end if
	if( env.clopt.profile <> FB_PROFILE_OPT_NONE ) then
		return FALSE
	end if

	'' gcc/clang/llc cu -O1+ inlinează singuri, și mai bine: C-ul emis de fbc pentru
	'' accesul direct (fără parametrul pointer) îi încurcă analiza de aliasing
	'' (măsurat pe Geom3DKit, gcc -O2: 0.037 s cu apeluri, 0.055 s inlinat de noi)
	select case( env.clopt.backend )
	case FB_BACKEND_GCC, FB_BACKEND_CLANG, FB_BACKEND_LLVM
		if( env.clopt.optlevel > 0 ) then
			return FALSE
		end if
	end select

	function = TRUE
end function

private function hIsStringType( byval dtype as integer ) as integer
	select case( typeGetDtAndPtrOnly( dtype ) )
	case FB_DATATYPE_STRING, FB_DATATYPE_FIXSTR, FB_DATATYPE_CHAR, _
	     FB_DATATYPE_WCHAR, FB_DATATYPE_USTRING, FB_DATATYPE_FIXUSTR
		function = TRUE
	case else
		function = FALSE
	end select
end function

'' parametrul (simbolul PARAM, care trăiește cât procedura) căruia îi aparține variabila
private function hFindParamOfVar _
	( _
		byval proc as FBSYMBOL ptr, _
		byval sym as FBSYMBOL ptr _
	) as FBSYMBOL ptr

	dim as FBSYMBOL ptr p = symbGetProcHeadParam( proc )
	while( p )
		if( p->param.var = sym ) then
			return p
		end if
		p = symbGetParamNext( p )
	wend

	function = NULL
end function

private function hIsParamInlinable( byval p as FBSYMBOL ptr ) as integer
	function = FALSE

	select case( symbGetParamMode( p ) )
	case FB_PARAMMODE_BYVAL
		'' doar scalari: un UDT byval ar cere copierea lui
		select case( typeGetClass( symbGetType( p ) ) )
		case FB_DATACLASS_INTEGER, FB_DATACLASS_FPOINT
		case else
			exit function
		end select
		if( typeGetDtAndPtrOnly( symbGetType( p ) ) = FB_DATATYPE_STRUCT ) then
			exit function
		end if

	case FB_PARAMMODE_BYREF
		'' corpul doar citește prin pointer; tipul țintă contează doar la șiruri
		'' (copie temporară + copy-back la apel)

	case else
		'' bydesc, vararg
		exit function
	end select

	if( hIsStringType( symbGetType( p ) ) ) then
		exit function
	end if

	'' va_list (cva_list): vezi astInlineCapture()
	if( typeGetMangleDt( symbGetFullType( p ) ) <> 0 ) then
		exit function
	end if

	function = TRUE
end function

'' Expresia e acceptată dacă folosește doar parametri (fiecare inlinabil), constante,
'' câmpuri, dereferențieri și operatori fără etichete. Fără apeluri, fără variabile locale,
'' statice sau globale, fără verificări -exx.
private function hIsExprInlinable _
	( _
		byval proc as FBSYMBOL ptr, _
		byval n as ASTNODE ptr, _
		byref nodes as integer _
	) as integer

	dim as FBSYMBOL ptr p = any

	if( n = NULL ) then
		return TRUE
	end if

	function = FALSE

	nodes += 1
	if( nodes > INLINE_MAXNODES ) then
		exit function
	end if

	select case as const( n->class )
	case AST_NODECLASS_CONST
		if( hIsStringType( n->dtype ) ) then
			exit function
		end if

	case AST_NODECLASS_VAR
		if( n->var_.ofs <> 0 ) then
			exit function
		end if
		p = hFindParamOfVar( proc, n->sym )
		if( p = NULL ) then
			exit function
		end if
		if( hIsParamInlinable( p ) = FALSE ) then
			exit function
		end if

	case AST_NODECLASS_DEREF, AST_NODECLASS_FIELD, AST_NODECLASS_CONV, AST_NODECLASS_IDX

	case AST_NODECLASS_BOP, AST_NODECLASS_UOP
		'' etichete interne (alocate la parsare) nu se pot duplica
		if( n->op.ex <> NULL ) then
			exit function
		end if

	case else
		exit function
	end select

	if( hIsExprInlinable( proc, n->l, nodes ) = FALSE ) then
		exit function
	end if

	function = hIsExprInlinable( proc, n->r, nodes )
end function

'' VAR(variabila parametrului) -> VAR(simbolul PARAM); ARG->sym la apel e același PARAM
private sub hParamVarsToParams( byval proc as FBSYMBOL ptr, byval n as ASTNODE ptr )
	if( n = NULL ) then
		exit sub
	end if

	if( n->class = AST_NODECLASS_VAR ) then
		n->sym = hFindParamOfVar( proc, n->sym )
		assert( n->sym <> NULL )
	end if

	hParamVarsToParams( proc, n->l )
	hParamVarsToParams( proc, n->r )
end sub

private function hIsResultVar( byval n as ASTNODE ptr, byval res as FBSYMBOL ptr ) as integer
	function = FALSE
	if( n = NULL ) then
		exit function
	end if
	if( n->class <> AST_NODECLASS_VAR ) then
		exit function
	end if
	if( n->sym <> res ) then
		exit function
	end if
	function = (n->var_.ofs = 0)
end function

'' Caută forma pe care o lasă astProcEnd() pentru `return expr` / `function = expr`:
''   [DECL fb$result] LABEL init; ASSIGN(fb$result, expr); [JMP exit]; LABEL exit;
''   LOAD fb$result
'' (plus eventuale noduri DBG cu -g). Întoarce expr sau NULL.
private function hFindReturnExpr( byval procnode as ASTNODE ptr ) as ASTNODE ptr
	dim as FBSYMBOL ptr proc = procnode->sym
	dim as FBSYMBOL ptr res = symbGetProcResult( proc )
	dim as ASTNODE ptr n = any, expr = NULL
	dim as integer loaded = FALSE

	function = NULL

	if( res = NULL ) then
		exit function
	end if

	n = procnode->l
	while( n )
		'' nimic nu mai poate urma după încărcarea rezultatului
		if( loaded ) then
			exit function
		end if

		select case as const( n->class )
		case AST_NODECLASS_DBG, AST_NODECLASS_NOP

		case AST_NODECLASS_DECL
			if( n->sym <> res ) then
				exit function
			end if

		case AST_NODECLASS_LABEL
			if( (n->sym <> procnode->block.initlabel) and _
			    (n->sym <> procnode->block.exitlabel) ) then
				exit function
			end if

		case AST_NODECLASS_BRANCH
			if( (n->op.op <> AST_OP_JMP) or (n->op.ex <> procnode->block.exitlabel) ) then
				exit function
			end if

		case AST_NODECLASS_ASSIGN
			'' o singură atribuire a rezultatului
			if( expr <> NULL ) then
				exit function
			end if
			if( hIsResultVar( n->l, res ) = FALSE ) then
				exit function
			end if
			expr = n->r

		case AST_NODECLASS_LOAD
			if( hIsResultVar( n->l, res ) = FALSE ) then
				exit function
			end if
			loaded = TRUE

		case else
			exit function
		end select

		n = n->next
	wend

	if( loaded = FALSE ) then
		exit function
	end if

	function = expr
end function

'' ---------------------------------------------------------------------------------------
'' v2: corpuri formate din instrucțiuni
''
'' SUB-urile și metodele, constructorii și funcțiile care întorc un UDT prin pointerul
'' ascuns (operator + pe Vec3) au corpul o listă de instrucțiuni: ASSIGN, MEM (golirea
'' câmpurilor în constructori) și LINK, peste expresiile din v1 plus ADDROF și
'' temporarele procedurii (rămase din inline-urile deja făcute în corp). Fără variabile
'' locale declarate, fără etichete în afară de init/exit, fără apeluri rămase.
''
'' Temporarele procedurii și parametrul rezultat ascuns se șterg la flush, deci în șablon
'' sunt înlocuite cu simboluri-substitut (copii ale tipului lor, alocate aici și
'' nefolosite de altcineva). La apel ele devin temporare noi ale apelantului, respectiv
'' @tmpres al apelului.

'' cel mult atâtea noduri în șablonul cu instrucțiuni
const INLINE_MAXSTMTNODES = 192

'' cel mult atâtea temporare ale procedurii într-un șablon
const INLINE_MAXTEMPS = 32

type INLINE_CAPTURE
	proc            as FBSYMBOL ptr
	res             as FBSYMBOL ptr         '' parametrul rezultat ascuns, sau NULL
	nodes           as integer
	ntemps          as integer
	temps(0 to INLINE_MAXTEMPS-1) as FBSYMBOL ptr
end type

'' variabila unui parametru sau pointerul rezultat: nu se scriu și nu li se ia adresa
private function hIsProcParamVar( byref ctx as INLINE_CAPTURE, byval n as ASTNODE ptr ) as integer
	function = FALSE
	if( n = NULL ) then
		exit function
	end if
	if( n->class <> AST_NODECLASS_VAR ) then
		exit function
	end if
	if( n->sym = ctx.res ) then
		return TRUE
	end if
	function = (hFindParamOfVar( ctx.proc, n->sym ) <> NULL)
end function

private function hCaptureVar _
	( _
		byref ctx as INLINE_CAPTURE, _
		byval sym as FBSYMBOL ptr, _
		byval ofs as longint _
	) as integer

	dim as FBSYMBOL ptr p = any

	function = FALSE

	if( sym = NULL ) then
		exit function
	end if

	if( sym = ctx.res ) then
		return (ofs = 0)
	end if

	p = hFindParamOfVar( ctx.proc, sym )
	if( p ) then
		if( ofs <> 0 ) then
			exit function
		end if
		return hIsParamInlinable( p )
	end if

	'' altfel doar temporarele procedurii
	if( symbIsTemp( sym ) = FALSE ) then
		exit function
	end if
	if( symbIsStatic( sym ) or symbIsShared( sym ) ) then
		exit function
	end if
	if( hIsStringType( symbGetType( sym ) ) ) then
		exit function
	end if
	if( typeHasDtor( symbGetType( sym ), symbGetSubtype( sym ) ) ) then
		exit function
	end if

	for i as integer = 0 to ctx.ntemps - 1
		if( ctx.temps(i) = sym ) then
			return TRUE
		end if
	next
	if( ctx.ntemps >= INLINE_MAXTEMPS ) then
		exit function
	end if
	ctx.temps(ctx.ntemps) = sym
	ctx.ntemps += 1

	function = TRUE
end function

'' astOptAssignment a transformat deja corpul procedurii: "d = d op e" a devenit un BOP/UOP
'' la nivel de instrucțiune fără AST_OPOPT_ALLOCRES (self-op, rezultatul scris direct în d).
'' Forma asta nu supraviețuiește substituției și astOptimizeTree-ului din apelant (pe gas64
'' scrierea înapoi se pierdea) și ascunde scrierea de analiza de alias. Pe clona din șablon
'' refacem forma canonică ASSIGN(d, d op e); astOptAssignment o reface în apelant.
private function hUnSelf( byval n as ASTNODE ptr, byref ok as integer ) as ASTNODE ptr
	dim as ASTNODE ptr a = any

	function = n

	if( n = NULL ) then
		exit function
	end if

	select case as const( n->class )
	case AST_NODECLASS_LINK
		n->l = hUnSelf( n->l, ok )
		n->r = hUnSelf( n->r, ok )

	case AST_NODECLASS_BOP, AST_NODECLASS_UOP
		'' un salt condiționat (op.ex <> NULL) nu e self-op; hCaptureNode îl respinge oricum
		if( (n->op.ex = NULL) andalso ((n->op.options and AST_OPOPT_ALLOCRES) = 0) ) then
			n->op.options or= AST_OPOPT_ALLOCRES
			a = astNewASSIGN( astCloneTree( n->l ), n, AST_OPOPT_DONTCHKPTR )
			if( a = NULL ) then
				ok = FALSE
			else
				function = a
			end if
		end if
	end select
end function

private function hCaptureNode( byref ctx as INLINE_CAPTURE, byval n as ASTNODE ptr ) as integer
	if( n = NULL ) then
		return TRUE
	end if

	function = FALSE

	ctx.nodes += 1
	if( ctx.nodes > INLINE_MAXSTMTNODES ) then
		exit function
	end if

	select case as const( n->class )
	case AST_NODECLASS_CONST
		if( hIsStringType( n->dtype ) ) then
			exit function
		end if

	case AST_NODECLASS_VAR
		if( hCaptureVar( ctx, n->sym, n->var_.ofs ) = FALSE ) then
			exit function
		end if

	case AST_NODECLASS_IDX, AST_NODECLASS_DEREF, AST_NODECLASS_FIELD, _
	     AST_NODECLASS_CONV, AST_NODECLASS_LINK

	case AST_NODECLASS_BOP, AST_NODECLASS_UOP
		if( n->op.ex <> NULL ) then
			exit function
		end if

	case AST_NODECLASS_ADDROF, AST_NODECLASS_ASSIGN
		if( hIsProcParamVar( ctx, n->l ) ) then
			exit function
		end if

	case AST_NODECLASS_MEM
		select case( n->mem.op )
		case AST_OP_MEMMOVE, AST_OP_MEMFILL
		case else
			exit function
		end select
		if( hIsProcParamVar( ctx, n->l ) ) then
			exit function
		end if

	case else
		exit function
	end select

	if( hCaptureNode( ctx, n->l ) = FALSE ) then
		exit function
	end if

	function = hCaptureNode( ctx, n->r )
end function

private function hNewPlaceholder( byval sym as FBSYMBOL ptr ) as FBSYMBOL ptr
	dim as FBSYMBOL ptr ph = xcallocate( sizeof( FBSYMBOL ) )
	ph->class = FB_SYMBCLASS_VAR
	ph->attrib = FB_SYMBATTRIB_TEMP
	ph->typ = sym->typ
	ph->subtype = sym->subtype
	ph->lgt = sym->lgt
	function = ph
end function

private sub hCaptureMapSyms _
	( _
		byref ctx as INLINE_CAPTURE, _
		byval n as ASTNODE ptr, _
		byval resph as FBSYMBOL ptr, _
		byval phs as FBSYMBOL ptr ptr _
	)

	dim as FBSYMBOL ptr p = any

	if( n = NULL ) then
		exit sub
	end if

	select case( n->class )
	case AST_NODECLASS_VAR, AST_NODECLASS_IDX
		if( n->sym = ctx.res ) then
			n->sym = resph
		else
			p = hFindParamOfVar( ctx.proc, n->sym )
			if( p ) then
				n->sym = p
			else
				for i as integer = 0 to ctx.ntemps - 1
					if( ctx.temps(i) = n->sym ) then
						n->sym = phs[i]
						exit for
					end if
				next
			end if
		end if
	end select

	hCaptureMapSyms( ctx, n->l, resph, phs )
	hCaptureMapSyms( ctx, n->r, resph, phs )
end sub

private sub hCaptureStmts( byval procnode as ASTNODE ptr )
	dim as FBSYMBOL ptr proc = procnode->sym, p = any, resph = NULL
	dim as FBSYMBOL ptr ptr phs = any
	dim as ASTNODE ptr n = any, nxt = any, tpl = NULL, c = any
	dim as integer ok = any
	dim as integer seenexit = FALSE
	dim as INLINE_CAPTURE ctx

	ctx.proc = proc

	if( symbProcReturnsOnStack( proc ) ) then
		ctx.res = symbGetProcResult( proc )
		if( ctx.res = NULL ) then
			exit sub
		end if
		'' tmpres-ul apelului ar fi distrus după instrucțiune; lăsăm apelul real
		if( typeHasDtor( symbGetType( proc ), symbGetSubtype( proc ) ) ) then
			exit sub
		end if
	end if

	if( symbIsDestructor0( proc ) or symbIsDestructor1( proc ) ) then
		exit sub
	end if

	'' toți parametrii, și cei nefolosiți (argumentul lor ar cere copii de șir etc.)
	p = symbGetProcHeadParam( proc )
	while( p )
		if( hIsParamInlinable( p ) = FALSE ) then
			exit sub
		end if
		p = symbGetParamNext( p )
	wend

	n = procnode->l
	while( n )
		select case as const( n->class )
		case AST_NODECLASS_DBG, AST_NODECLASS_NOP

		case AST_NODECLASS_LABEL
			if( n->sym = procnode->block.exitlabel ) then
				seenexit = TRUE
			elseif( n->sym <> procnode->block.initlabel ) then
				exit sub
			end if

		case AST_NODECLASS_BRANCH
			'' doar saltul lui `return` / `exit sub` chiar înaintea etichetei de ieșire
			if( (n->op.op <> AST_OP_JMP) or (n->op.ex <> procnode->block.exitlabel) ) then
				exit sub
			end if
			nxt = n->next
			while( nxt )
				select case( nxt->class )
				case AST_NODECLASS_DBG, AST_NODECLASS_NOP
					nxt = nxt->next
				case else
					exit while
				end select
			wend
			if( nxt = NULL ) then
				exit sub
			end if
			if( (nxt->class <> AST_NODECLASS_LABEL) orelse (nxt->sym <> procnode->block.exitlabel) ) then
				exit sub
			end if

		case AST_NODECLASS_LOAD
			'' întoarcerea pointerului rezultat
			if( (seenexit = FALSE) or (ctx.res = NULL) ) then
				exit sub
			end if
			if( hIsResultVar( n->l, ctx.res ) = FALSE ) then
				exit sub
			end if

		case else
			if( seenexit ) then
				exit sub
			end if
			ok = TRUE
			c = hUnSelf( astCloneTree( n ), ok )
			if( ok ) then
				ok = hCaptureNode( ctx, c )
			end if
			if( ok = FALSE ) then
				if( c ) then
					astDelTree( c )
				end if
				if( tpl ) then
					astDelTree( tpl )
				end if
				exit sub
			end if
			tpl = astNewLINK( tpl, c, AST_LINK_RETURN_NONE )
		end select

		n = n->next
	wend

	if( seenexit = FALSE ) then
		if( tpl ) then
			astDelTree( tpl )
		end if
		exit sub
	end if

	if( tpl = NULL ) then
		tpl = astNewNOP( )
	end if

	'' substitutele trăiesc cât compilarea (nu se eliberează)
	if( ctx.res ) then
		resph = hNewPlaceholder( ctx.res )
	end if
	phs = xcallocate( (ctx.ntemps + 1) * sizeof( FBSYMBOL ptr ) )
	for i as integer = 0 to ctx.ntemps - 1
		phs[i] = hNewPlaceholder( ctx.temps(i) )
	next

	hCaptureMapSyms( ctx, tpl, resph, phs )

	symbProcAllocExt( proc )
	proc->proc.ext->inlinestmt = tpl
	proc->proc.ext->inlineres = resph
	proc->proc.ext->inlinetmps = phs
end sub

'' Apelat din astProcEnd() pe corpul complet, înainte de flush.
sub astInlineCapture( byval procnode as ASTNODE ptr )
	dim as FBSYMBOL ptr proc = procnode->sym
	dim as FBSYMBOL ptr p = any
	dim as ASTNODE ptr expr = any, tpl = any
	dim as integer nodes = 0

	if( astInlineIsEnabled( ) = FALSE ) then
		exit sub
	end if

	if( procnode->block.proc.ismain ) then
		exit sub
	end if

	if( symbIsNaked( proc ) ) then
		exit sub
	end if

	'' rezultatul unei proceduri throwable e verificat la apel (rtlErrorCheck)
	if( symbGetIsThrowable( proc ) ) then
		exit sub
	end if

	'' vararg: corpul ar folosi va_* peste cadrul apelului
	p = symbGetProcTailParam( proc )
	if( p <> NULL ) then
		if( symbGetParamMode( p ) = FB_PARAMMODE_VARARG ) then
			exit sub
		end if
	end if

	if( symbIsReturnByRef( proc ) ) then
		exit sub
	end if

	'' SUB-uri, constructori și funcții care întorc un UDT prin pointerul ascuns
	if( (typeGetDtAndPtrOnly( symbGetType( proc ) ) = FB_DATATYPE_VOID) orelse _
	    symbProcReturnsOnStack( proc ) ) then
		hCaptureStmts( procnode )
		exit sub
	end if

	if( proc->proc.ext = NULL ) then
		exit sub
	end if

	'' rezultat scalar întors prin valoare
	select case( typeGetClass( symbGetType( proc ) ) )
	case FB_DATACLASS_INTEGER, FB_DATACLASS_FPOINT
	case else
		exit sub
	end select
	select case( typeGetDtAndPtrOnly( symbGetType( proc ) ) )
	case FB_DATATYPE_VOID, FB_DATATYPE_STRUCT
		exit sub
	end select
	if( hIsStringType( symbGetType( proc ) ) ) then
		exit sub
	end if

	'' Rezultatul unui apel e o copie, dar expresia inlinată poate fi chiar variabila
	'' argumentului. cva_arg() își avansează operandul pe loc, deci pe un va_list
	'' (tip cu modificator de mangling) ar modifica variabila apelantului.
	if( typeGetMangleDt( symbGetFullType( proc ) ) <> 0 ) then
		exit sub
	end if

	expr = hFindReturnExpr( procnode )
	if( expr = NULL ) then
		exit sub
	end if

	if( hIsExprInlinable( proc, expr, nodes ) = FALSE ) then
		exit sub
	end if

	tpl = astCloneTree( expr )
	hParamVarsToParams( proc, tpl )

	'' atribuirea făcea conversia implicită la tipul rezultatului
	if( (typeGetDtAndPtrOnly( astGetFullType( tpl ) ) <> typeGetDtAndPtrOnly( symbGetFullType( proc ) )) or _
	    (astGetSubtype( tpl ) <> symbGetSubtype( proc )) ) then
		tpl = astNewCONV( symbGetFullType( proc ), symbGetSubtype( proc ), tpl, AST_CONVOPT_DONTWARNCONST )
		if( tpl = NULL ) then
			exit sub
		end if
	end if

	proc->proc.ext->inlinetpl = tpl
end sub

private function hCountNodes( byval n as ASTNODE ptr ) as integer
	if( n = NULL ) then
		return 0
	end if
	function = 1 + hCountNodes( n->l ) + hCountNodes( n->r )
end function

private function hCountUses( byval n as ASTNODE ptr, byval param as FBSYMBOL ptr ) as integer
	if( n = NULL ) then
		return 0
	end if
	function = iif( (n->class = AST_NODECLASS_VAR) and (n->sym = param), 1, 0 ) + _
	           hCountUses( n->l, param ) + hCountUses( n->r, param )
end function

'' fiecare VAR(param) din n devine o clonă a lui arg (sau VAR(tmp))
private function hSubstParam _
	( _
		byval n as ASTNODE ptr, _
		byval param as FBSYMBOL ptr, _
		byval arg as ASTNODE ptr, _
		byval tmp as FBSYMBOL ptr _
	) as ASTNODE ptr

	if( n = NULL ) then
		return NULL
	end if

	if( (n->class = AST_NODECLASS_VAR) and (n->sym = param) ) then
		astDelNode( n )
		if( tmp ) then
			return astNewVAR( tmp )
		end if
		return astCloneTree( arg )
	end if

	n->l = hSubstParam( n->l, param, arg, tmp )
	n->r = hSubstParam( n->r, param, arg, tmp )

	function = n
end function

'' operatori care, pe constante, pot da eroare de compilare (împărțire la zero, shift-uri)
private function hIsRiskyConstOp( byval op as integer ) as integer
	select case( op )
	case AST_OP_DIV, AST_OP_INTDIV, AST_OP_MOD, AST_OP_SHL, AST_OP_SHR
		function = TRUE
	case else
		function = FALSE
	end select
end function

private function hHasRiskyConstOp( byval n as ASTNODE ptr ) as integer
	if( n = NULL ) then
		return FALSE
	end if
	if( n->class = AST_NODECLASS_BOP ) then
		if( hIsRiskyConstOp( n->op.op ) ) then
			return TRUE
		end if
	end if
	function = hHasRiskyConstOp( n->l ) orelse hHasRiskyConstOp( n->r )
end function

private function hHasFloat( byval n as ASTNODE ptr ) as integer
	if( n = NULL ) then
		return FALSE
	end if
	if( typeGetClass( astGetDataType( n ) ) = FB_DATACLASS_FPOINT ) then
		return TRUE
	end if
	function = hHasFloat( n->l ) orelse hHasFloat( n->r )
end function

'' Backend-urile presupun că un nod cu toți operanzii constanți a fost deja pliat la
'' creare (gas64 ar emite `movsxd reg, imm`). După substituirea parametrilor cu constante
'' se refac nodurile respective prin constructorii lor, care pliază.
private function hRefoldConsts( byval n as ASTNODE ptr ) as ASTNODE ptr
	dim as ASTNODE ptr l = any, r = any, folded = any
	dim as integer dtype = any
	dim as FBSYMBOL ptr subtype = any

	if( n = NULL ) then
		return NULL
	end if

	n->l = hRefoldConsts( n->l )
	n->r = hRefoldConsts( n->r )
	l = n->l
	r = n->r

	select case as const( n->class )
	case AST_NODECLASS_CONV
		if( astIsCONST( l ) ) then
			dtype = n->dtype
			subtype = n->subtype
			folded = astNewCONV( dtype, subtype, l, AST_CONVOPT_DONTCHKPTR or AST_CONVOPT_DONTWARNCONST )
			if( folded ) then
				astDelNode( n )
				n = folded
			end if
		end if

	case AST_NODECLASS_UOP
		if( astIsCONST( l ) ) then
			folded = astNewUOP( n->op.op, l )
			if( folded ) then
				astDelNode( n )
				n = folded
			end if
		end if

	case AST_NODECLASS_BOP
		if( astIsCONST( l ) andalso astIsCONST( r ) ) then
			'' hInlineCall() nu pune constante în operatorii riscanți
			assert( hIsRiskyConstOp( n->op.op ) = FALSE )
			folded = astNewBOP( n->op.op, l, r, NULL, n->op.options )
			if( folded ) then
				astDelNode( n )
				n = folded
			end if
		end if

	case AST_NODECLASS_DEREF
		if( astIsCONST( l ) ) then
			n->ptr.ofs += astConstFlushToInt( l )
			n->l = NULL
		end if
	end select

	function = n
end function

'' x87 (x86 32-bit fără -fpu sse) calculează în registre de 80 de biți. Apelul real
'' rotunjește la tipul declarat de două ori: argumentul BYVAL când e pus pe stivă și
'' rezultatul când e scris în fb$result. Inlinat, rotunjirile trebuie păstrate.
private function hIsX87( ) as integer
	function = (fbGetCpuFamily( ) = FB_CPUFAMILY_X86) and (env.clopt.fputype <> FB_FPUTYPE_SSE)
end function

'' o valoare float citită direct din memorie are deja precizia tipului ei
private function hIsExactFloat( byval n as ASTNODE ptr ) as integer
	if( typeGetClass( astGetDataType( n ) ) <> FB_DATACLASS_FPOINT ) then
		return TRUE
	end if
	select case( n->class )
	case AST_NODECLASS_VAR, AST_NODECLASS_CONST, AST_NODECLASS_FIELD, _
	     AST_NODECLASS_DEREF, AST_NODECLASS_IDX
		function = TRUE
	case else
		function = FALSE
	end select
end function

private function hViaTemp( byval expr as ASTNODE ptr ) as ASTNODE ptr
	dim as FBSYMBOL ptr tmp = symbAddTempVar( astGetFullType( expr ), astGetSubtype( expr ) )
	function = astNewLINK( astNewASSIGN( astNewVAR( tmp ), expr, AST_OPOPT_ISINI or AST_OPOPT_DONTCHKPTR ), _
	                       astNewVAR( tmp ), AST_LINK_RETURN_RIGHT )
end function

'' ---------------------------------------------------------------------------------------
'' v2: analiză de aliasing pe simboluri și expandarea șabloanelor cu instrucțiuni

'' cel mult atâtea instrucțiuni într-o expandare
const INLINE_MAXSTMTS = 512

'' cel mult atâtea simboluri într-o mulțime de citiri/scrieri (peste: "necunoscut")
const INLINE_MAXSET = 64

'' instrucțiunea în care se face inline (pentru adresele luate ale temporarelor)
dim shared as ASTNODE ptr inl_root

type INLINE_SET
	n               as integer
	syms(0 to INLINE_MAXSET-1) as FBSYMBOL ptr
	unknown         as integer          '' memorie necunoscută (prin pointer, apel)
end type

type INLINE_EXPAND
	nstmts          as integer
	stmts(0 to INLINE_MAXSTMTS-1) as ASTNODE ptr
	nfresh          as integer
	fresh(0 to INLINE_MAXSET-1) as FBSYMBOL ptr     '' temporarele create de expandare
	overflow        as integer
end type

'' efecte: apeluri (astHasSideFx), dar și atribuiri/goliri rămase din inline-urile din argument
private function hHasEffects( byval n as ASTNODE ptr ) as integer
	if( n = NULL ) then
		return FALSE
	end if
	select case( n->class )
	case AST_NODECLASS_ASSIGN, AST_NODECLASS_MEM
		return TRUE
	end select
	if( astHasSideFx( n ) ) then
		return TRUE
	end if
	function = hHasEffects( n->l ) orelse hHasEffects( n->r )
end function

'' Ordinea în care backend-ul evaluează argumentele unui apel real (măsurată cu fbc fără
'' inline, tests/optimizations/inline_stmts.bas o verifică):
'' - gas (x86): strict în ordinea de push (ultimul parametru primul), fiecare argument
''   complet la locul lui;
'' - gas64: tot în ordinea de push, dar un operand de memorie e citit abia la apel: un VAR
''   (sau câmp al lui) în întregime, la IDX/DEREF doar valoarea (adresa e calculată la rând);
''   restul (CONV, BOP...) se calculează la locul lui;
'' - C (gcc): întâi argumentele cu efecte, apoi restul.
enum INLINE_ARGORDER
	INLINE_ARGORDER_C
	INLINE_ARGORDER_GAS
	INLINE_ARGORDER_GAS64
end enum

private function hArgOrder( ) as INLINE_ARGORDER
	select case( env.clopt.backend )
	case FB_BACKEND_GAS
		function = INLINE_ARGORDER_GAS
	case FB_BACKEND_GAS64
		function = INLINE_ARGORDER_GAS64
	case else
		function = INLINE_ARGORDER_C
	end select
end function

'' felul unui argument fără efecte pe gas64 (vezi hArgOrder())
enum INLINE_ARGKIND
	INLINE_ARGKIND_EARLY            '' calculat la locul lui
	INLINE_ARGKIND_LATE             '' citit integral la apel
	INLINE_ARGKIND_ADDR             '' adresa la locul lui, valoarea la apel
end enum

private function hArgKindGas64( byval n as ASTNODE ptr ) as INLINE_ARGKIND
	select case( n->class )
	case AST_NODECLASS_CONST, AST_NODECLASS_VAR
		function = INLINE_ARGKIND_LATE
	case AST_NODECLASS_FIELD
		if( symbFieldIsBitfield( n->sym ) ) then
			return INLINE_ARGKIND_EARLY
		end if
		function = hArgKindGas64( n->l )
	case AST_NODECLASS_IDX, AST_NODECLASS_DEREF
		function = INLINE_ARGKIND_ADDR
	case else
		function = INLINE_ARGKIND_EARLY
	end select
end function

'' indexul (în ordinea de push) ultimului argument cu efecte, -1 dacă nu e niciunul;
'' pe C nu contează (argumentele fără efecte se citesc oricum după toate efectele)
private function hLastEffectsArg( byval n as ASTNODE ptr ) as integer
	dim as ASTNODE ptr arg = n->r
	dim as integer idx = 0

	function = -1
	if( hArgOrder( ) = INLINE_ARGORDER_C ) then
		exit function
	end if
	while( arg )
		if( hHasEffects( arg->l ) ) then
			function = idx
		end if
		idx += 1
		arg = arg->r
	wend
end function

'' Un argument fără efecte, folosit în corp, pus în push înaintea ultimului argument cu
'' efecte, trebuie evaluat la locul lui (într-un temporar, în ordine) pe gas și gas64:
'' întoarce felul fixării (EARLY = valoarea, ADDR = doar adresa) sau LATE dacă nu trebuie.
private function hArgPin( byval a as ASTNODE ptr, byval idx as integer, byval lastfx as integer ) as INLINE_ARGKIND
	function = INLINE_ARGKIND_LATE
	if( (idx >= lastfx) orelse astIsCONST( a ) ) then
		exit function
	end if
	if( hArgOrder( ) = INLINE_ARGORDER_GAS64 ) then
		function = hArgKindGas64( a )
	else
		function = INLINE_ARGKIND_EARLY
	end if
end function

'' argument byref: conversiile între pointeri (și cele de const) nu contează, tipul
'' accesului îl dă DEREF-ul din șablon; un CONV rămas ar împiedica plierea DEREF(ADDROF(x))
private function hStripPtrConvs( byval a as ASTNODE ptr ) as ASTNODE ptr
	dim as ASTNODE ptr l = any
	while( a <> NULL )
		if( a->class <> AST_NODECLASS_CONV ) then
			exit while
		end if
		l = a->l
		if( l = NULL ) then
			exit while
		end if
		if( (typeIsPtr( a->dtype ) = FALSE) or (typeIsPtr( l->dtype ) = FALSE) ) then
			exit while
		end if
		astDelNode( a )
		a = l
	wend
	function = a
end function

'' LINK(S, R) / ADDROF(LINK(S, R)) / ADDROF(CALLCTOR(S, R)) din argument: S (instrucțiunile
'' unui inline anterior, sau apelul de constructor) se scoate în fața apelului, ca expresia
'' rămasă (de obicei VAR(tmpres)) să poată fi folosită direct
private function hHoistStmts( byref a as ASTNODE ptr ) as ASTNODE ptr
	dim as ASTNODE ptr hoisted = NULL, t = any, c = any

	do
		if( a = NULL ) then
			exit do
		end if

		if( (a->class = AST_NODECLASS_LINK) andalso (a->link.ret = AST_LINK_RETURN_RIGHT) ) then
			hoisted = astNewLINK( hoisted, a->l, AST_LINK_RETURN_NONE )
			t = a->r
			astDelNode( a )
			a = t
			continue do
		end if

		if( a->class = AST_NODECLASS_ADDROF ) then
			c = a->l
			if( c <> NULL ) then
				if( ((c->class = AST_NODECLASS_LINK) andalso (c->link.ret = AST_LINK_RETURN_RIGHT)) orelse _
				    (c->class = AST_NODECLASS_CALLCTOR) ) then
					hoisted = astNewLINK( hoisted, c->l, AST_LINK_RETURN_NONE )
					a->l = c->r
					astDelNode( c )
					continue do
				end if
			end if
		end if

		exit do
	loop

	function = hoisted
end function

private sub hSetAdd( byref set as INLINE_SET, byval sym as FBSYMBOL ptr )
	if( sym = NULL ) then
		set.unknown = TRUE
		exit sub
	end if
	for i as integer = 0 to set.n - 1
		if( set.syms(i) = sym ) then
			exit sub
		end if
	next
	if( set.n >= INLINE_MAXSET ) then
		set.unknown = TRUE
		exit sub
	end if
	set.syms(set.n) = sym
	set.n += 1
end sub

private function hSetHas( byref set as INLINE_SET, byval sym as FBSYMBOL ptr ) as integer
	for i as integer = 0 to set.n - 1
		if( set.syms(i) = sym ) then
			return TRUE
		end if
	next
	function = FALSE
end function

declare function hAddrBase _
	( _
		byval n as ASTNODE ptr, _
		byref ofs as longint, _
		byref ofsknown as integer _
	) as FBSYMBOL ptr

'' simbolul în care se află lvalue-ul n (și offset-ul, dacă e constant), sau NULL dacă
'' adresa vine dintr-un pointer oarecare
private function hLvalBase _
	( _
		byval n as ASTNODE ptr, _
		byref ofs as longint, _
		byref ofsknown as integer _
	) as FBSYMBOL ptr

	function = NULL
	if( n = NULL ) then
		exit function
	end if

	select case( n->class )
	case AST_NODECLASS_VAR
		ofs += n->var_.ofs
		function = n->sym
	case AST_NODECLASS_IDX
		ofsknown = FALSE
		function = n->sym
	case AST_NODECLASS_FIELD
		function = hLvalBase( n->l, ofs, ofsknown )
	case AST_NODECLASS_DEREF
		ofs += n->ptr.ofs
		function = hAddrBase( n->l, ofs, ofsknown )
	end select
end function

'' simbolul spre care arată expresia-adresă n: ADDROF(lvalue), eventual sub CONV-uri
'' între pointeri
private function hAddrBase _
	( _
		byval n as ASTNODE ptr, _
		byref ofs as longint, _
		byref ofsknown as integer _
	) as FBSYMBOL ptr

	function = NULL
	if( n = NULL ) then
		exit function
	end if

	select case( n->class )
	case AST_NODECLASS_CONV
		if( typeIsPtr( n->dtype ) andalso (n->l <> NULL) ) then
			if( typeIsPtr( n->l->dtype ) ) then
				function = hAddrBase( n->l, ofs, ofsknown )
			end if
		end if
	case AST_NODECLASS_ADDROF
		function = hLvalBase( n->l, ofs, ofsknown )
	case AST_NODECLASS_BOP
		'' pointer +/- constantă (deja în octeți: aritmetica de pointeri e scalată la creare)
		if( typeIsPtr( n->dtype ) andalso (n->l <> NULL) andalso astIsCONST( n->r ) ) then
			if( typeIsPtr( n->l->dtype ) andalso (typeGetClass( n->r->dtype ) = FB_DATACLASS_INTEGER) ) then
				select case( n->op.op )
				case AST_OP_ADD
					ofs += astConstGetInt( n->r )
					function = hAddrBase( n->l, ofs, ofsknown )
				case AST_OP_SUB
					ofs -= astConstGetInt( n->r )
					function = hAddrBase( n->l, ofs, ofsknown )
				end select
			end if
		end if
	end select
end function

private function hLvalSym( byval n as ASTNODE ptr ) as FBSYMBOL ptr
	dim as longint ofs = 0
	dim as integer ofsknown = TRUE
	function = hLvalBase( n, ofs, ofsknown )
end function

'' ținta unui MEM: forma adresă (ADDROF, pusă de astNewMEM pentru blocuri mari) sau lvalue
private function hMemDstSym _
	( _
		byval d as ASTNODE ptr, _
		byref ofs as longint, _
		byref ofsknown as integer _
	) as FBSYMBOL ptr

	function = NULL
	if( d = NULL ) then
		exit function
	end if

	select case( d->class )
	case AST_NODECLASS_ADDROF
		function = hLvalBase( d->l, ofs, ofsknown )
	case AST_NODECLASS_VAR, AST_NODECLASS_IDX, AST_NODECLASS_FIELD, AST_NODECLASS_DEREF
		if( typeIsPtr( d->dtype ) = FALSE ) then
			function = hLvalBase( d, ofs, ofsknown )
		end if
	end select
end function

'' ce memorie citește n; isaddr: n e doar calculul unei adrese (sub ADDROF, ținta unei
'' atribuiri), deci baza lui nu e citită
private sub hCollectReads _
	( _
		byval n as ASTNODE ptr, _
		byref set as INLINE_SET, _
		byval isaddr as integer _
	)

	dim as FBSYMBOL ptr bsym = any

	if( n = NULL ) then
		exit sub
	end if

	select case as const( n->class )
	case AST_NODECLASS_VAR
		if( isaddr = FALSE ) then
			hSetAdd( set, n->sym )
		end if

	case AST_NODECLASS_IDX
		if( isaddr = FALSE ) then
			hSetAdd( set, n->sym )
		end if
		hCollectReads( n->l, set, FALSE )

	case AST_NODECLASS_FIELD
		hCollectReads( n->l, set, isaddr )

	case AST_NODECLASS_DEREF
		if( isaddr = FALSE ) then
			bsym = hLvalSym( n )
			if( bsym ) then
				hSetAdd( set, bsym )
			else
				set.unknown = TRUE
			end if
		end if
		hCollectReads( n->l, set, FALSE )

	case AST_NODECLASS_ADDROF
		hCollectReads( n->l, set, TRUE )

	case AST_NODECLASS_ASSIGN
		hCollectReads( n->l, set, TRUE )
		hCollectReads( n->r, set, FALSE )

	case AST_NODECLASS_MEM
		if( n->l <> NULL ) then
			hCollectReads( n->l, set, (n->l->class <> AST_NODECLASS_ADDROF) )
		end if
		if( n->mem.op = AST_OP_MEMFILL ) then
			hCollectReads( n->r, set, FALSE )
		elseif( n->r <> NULL ) then
			'' sursa: ADDROF(x) sau lvalue, citită
			if( n->r->class = AST_NODECLASS_ADDROF ) then
				hCollectReads( n->r->l, set, FALSE )
			else
				hCollectReads( n->r, set, FALSE )
			end if
		end if

	case AST_NODECLASS_CALL
		set.unknown = TRUE
		hCollectReads( n->l, set, FALSE )
		hCollectReads( n->r, set, FALSE )

	case else
		hCollectReads( n->l, set, FALSE )
		hCollectReads( n->r, set, FALSE )
	end select
end sub

private sub hAddWriteLval( byval lv as ASTNODE ptr, byref set as INLINE_SET )
	hSetAdd( set, hLvalSym( lv ) )
end sub

'' ce memorie poate scrie n
private sub hCollectWrites( byval n as ASTNODE ptr, byref set as INLINE_SET )
	dim as longint ofs = any
	dim as integer ofsknown = any

	if( n = NULL ) then
		exit sub
	end if

	select case as const( n->class )
	case AST_NODECLASS_ASSIGN
		hAddWriteLval( n->l, set )

	case AST_NODECLASS_MEM
		ofs = 0
		ofsknown = TRUE
		select case( n->mem.op )
		case AST_OP_MEMFILL, AST_OP_MEMMOVE, AST_OP_SIMD
			hSetAdd( set, hMemDstSym( n->l, ofs, ofsknown ) )
		case AST_OP_MEMSWAP
			hSetAdd( set, hMemDstSym( n->l, ofs, ofsknown ) )
			hSetAdd( set, hMemDstSym( n->r, ofs, ofsknown ) )
		case else
			set.unknown = TRUE
		end select

	case AST_NODECLASS_CALL
		set.unknown = TRUE

	case AST_NODECLASS_CONST, AST_NODECLASS_VAR, AST_NODECLASS_IDX, AST_NODECLASS_FIELD, _
	     AST_NODECLASS_DEREF, AST_NODECLASS_CONV, AST_NODECLASS_BOP, AST_NODECLASS_UOP, _
	     AST_NODECLASS_ADDROF, AST_NODECLASS_LINK, AST_NODECLASS_ARG, AST_NODECLASS_IIF, _
	     AST_NODECLASS_NOP, AST_NODECLASS_CALLCTOR

	case else
		'' noduri pe care analiza nu le cunoaște: orice
		set.unknown = TRUE
	end select

	hCollectWrites( n->l, set )
	hCollectWrites( n->r, set )
end sub

private function hTakesAddrOf( byval n as ASTNODE ptr, byval sym as FBSYMBOL ptr ) as integer
	if( n = NULL ) then
		return FALSE
	end if
	if( n->class = AST_NODECLASS_ADDROF ) then
		if( hLvalSym( n->l ) = sym ) then
			return TRUE
		end if
	end if
	function = hTakesAddrOf( n->l, sym ) orelse hTakesAddrOf( n->r, sym )
end function

'' Un temporar scalar al căruia adresa nu e luată nicăieri în instrucțiune nu poate fi
'' atins printr-un pointer și nici de un apel.
private function hIsSafeSym( byref ex as INLINE_EXPAND, byval sym as FBSYMBOL ptr ) as integer
	function = FALSE

	if( symbIsTemp( sym ) = FALSE ) then
		exit function
	end if
	if( symbIsStatic( sym ) or symbIsShared( sym ) ) then
		exit function
	end if
	if( typeGetDtAndPtrOnly( symbGetType( sym ) ) = FB_DATATYPE_STRUCT ) then
		exit function
	end if
	if( hIsStringType( symbGetType( sym ) ) ) then
		exit function
	end if

	if( hTakesAddrOf( inl_root, sym ) ) then
		exit function
	end if
	for i as integer = 0 to ex.nstmts - 1
		if( hTakesAddrOf( ex.stmts(i), sym ) ) then
			exit function
		end if
	next

	function = TRUE
end function

'' poate scrierea w schimba valoarea citită de r?
private function hClobbers _
	( _
		byref ex as INLINE_EXPAND, _
		byref w as INLINE_SET, _
		byref r as INLINE_SET _
	) as integer

	function = TRUE

	if( w.unknown ) then
		if( r.unknown ) then
			exit function
		end if
		for i as integer = 0 to r.n - 1
			if( hIsSafeSym( ex, r.syms(i) ) = FALSE ) then
				exit function
			end if
		next
	end if

	for i as integer = 0 to w.n - 1
		if( hSetHas( r, w.syms(i) ) ) then
			exit function
		end if
		if( r.unknown ) then
			if( hIsSafeSym( ex, w.syms(i) ) = FALSE ) then
				exit function
			end if
		end if
	next

	function = FALSE
end function

private sub hExpandAdd( byref ex as INLINE_EXPAND, byval n as ASTNODE ptr )
	if( n = NULL ) then
		exit sub
	end if

	'' lista LINK-urilor fără valoare se aplatizează, în ordinea de evaluare
	if( (n->class = AST_NODECLASS_LINK) andalso (n->link.ret = AST_LINK_RETURN_NONE) ) then
		hExpandAdd( ex, n->l )
		hExpandAdd( ex, n->r )
		astDelNode( n )
		exit sub
	end if

	if( ex.nstmts >= INLINE_MAXSTMTS ) then
		ex.overflow = TRUE
		'' păstrează ordinea: lipește de ultima instrucțiune
		ex.stmts(ex.nstmts - 1) = astNewLINK( ex.stmts(ex.nstmts - 1), n, AST_LINK_RETURN_NONE )
		exit sub
	end if

	ex.stmts(ex.nstmts) = n
	ex.nstmts += 1
end sub

private function hIsFresh( byref ex as INLINE_EXPAND, byval sym as FBSYMBOL ptr ) as integer
	for i as integer = 0 to ex.nfresh - 1
		if( ex.fresh(i) = sym ) then
			return TRUE
		end if
	next
	function = FALSE
end function

private function hNewFreshTemp _
	( _
		byref ex as INLINE_EXPAND, _
		byval dtype as integer, _
		byval subtype as FBSYMBOL ptr _
	) as FBSYMBOL ptr

	dim as FBSYMBOL ptr tmp = symbAddTempVar( dtype, subtype )
	if( ex.nfresh < INLINE_MAXSET ) then
		ex.fresh(ex.nfresh) = tmp
		ex.nfresh += 1
	end if
	function = tmp
end function

'' expresie fără efecte și fără noduri de control, care poate fi mutată sau duplicată
private function hIsPureExpr( byval n as ASTNODE ptr ) as integer
	if( n = NULL ) then
		return TRUE
	end if

	select case as const( n->class )
	case AST_NODECLASS_CONST
		if( hIsStringType( n->dtype ) ) then
			return FALSE
		end if
	case AST_NODECLASS_VAR, AST_NODECLASS_IDX, AST_NODECLASS_FIELD, AST_NODECLASS_DEREF, _
	     AST_NODECLASS_CONV, AST_NODECLASS_ADDROF
	case AST_NODECLASS_BOP, AST_NODECLASS_UOP
		if( n->op.ex <> NULL ) then
			return FALSE
		end if
	case else
		return FALSE
	end select

	function = hIsPureExpr( n->l ) andalso hIsPureExpr( n->r )
end function

private function hCountSymUses( byval n as ASTNODE ptr, byval sym as FBSYMBOL ptr ) as integer
	if( n = NULL ) then
		return 0
	end if
	function = iif( ((n->class = AST_NODECLASS_VAR) or (n->class = AST_NODECLASS_IDX)) and (n->sym = sym), 1, 0 ) + _
	           hCountSymUses( n->l, sym ) + hCountSymUses( n->r, sym )
end function

private function hWritesSym( byval n as ASTNODE ptr, byval sym as FBSYMBOL ptr ) as integer
	dim as INLINE_SET w
	hCollectWrites( n, w )
	function = hSetHas( w, sym )
end function

'' VAR(t) -> clona lui e (convertită la tipul lui t, în afară de pointeri: tipul accesului
'' îl dă DEREF-ul, iar un CONV ar împiedica plierea DEREF(ADDROF(x)))
private function hReplaceTemp _
	( _
		byval n as ASTNODE ptr, _
		byval t as FBSYMBOL ptr, _
		byval e as ASTNODE ptr _
	) as ASTNODE ptr

	dim as ASTNODE ptr c = any

	if( n = NULL ) then
		return NULL
	end if

	if( (n->class = AST_NODECLASS_VAR) andalso (n->sym = t) ) then
		assert( n->var_.ofs = 0 )
		c = astCloneTree( e )
		if( typeIsPtr( n->dtype ) = FALSE ) then
			if( (typeGetDtAndPtrOnly( astGetFullType( c ) ) <> typeGetDtAndPtrOnly( n->dtype )) or _
			    (astGetSubtype( c ) <> n->subtype) ) then
				c = astNewCONV( n->dtype, n->subtype, c, AST_CONVOPT_DONTCHKPTR or AST_CONVOPT_DONTWARNCONST )
			end if
		end if
		astDelNode( n )
		return c
	end if

	n->l = hReplaceTemp( n->l, t, e )
	n->r = hReplaceTemp( n->r, t, e )

	function = n
end function

'' Pune la loc expresia unui temporar creat de expandare (argument sau temporar al
'' șablonului), dacă nicio scriere dintre definiție și ultima folosire nu o poate schimba.
private sub hForwardTemps( byref ex as INLINE_EXPAND )
	dim as ASTNODE ptr s = any, e = any, u = any
	dim as FBSYMBOL ptr t = any
	dim as integer uses = any, last = any, ok = any, x87 = hIsX87( ), changed = any, passes = 0

	'' până nu se mai schimbă nimic: un temporar definit mai târziu (pointerul `this` al
	'' unui constructor inlinat) poate fi cel care face scrierile rezolvabile
	do
		changed = FALSE
		passes += 1
		for d as integer = 0 to ex.nstmts - 1
			s = ex.stmts(d)
			if( s = NULL ) then
				continue for
			end if
			if( s->class <> AST_NODECLASS_ASSIGN ) then
				continue for
			end if
			if( s->l->class <> AST_NODECLASS_VAR ) then
				continue for
			end if
			if( s->l->var_.ofs <> 0 ) then
				continue for
			end if
			t = s->l->sym
			if( hIsFresh( ex, t ) = FALSE ) then
				continue for
			end if
			if( typeGetDtAndPtrOnly( symbGetType( t ) ) = FB_DATATYPE_STRUCT ) then
				continue for
			end if
			e = s->r
			if( hIsPureExpr( e ) = FALSE ) then
				continue for
			end if

			'' o singură scriere (aceasta), adresa niciodată luată, folosit doar după
			uses = 0
			last = -1
			ok = TRUE
			for j as integer = 0 to ex.nstmts - 1
				if( (j = d) or (ex.stmts(j) = NULL) ) then
					continue for
				end if
				if( hWritesSym( ex.stmts(j), t ) orelse hTakesAddrOf( ex.stmts(j), t ) ) then
					ok = FALSE
					exit for
				end if
				dim as integer cnt = hCountSymUses( ex.stmts(j), t )
				if( cnt > 0 ) then
					if( j < d ) then
						ok = FALSE
						exit for
					end if
					uses += cnt
					last = j
				end if
			next
			if( ok = FALSE ) then
				continue for
			end if

			if( uses = 0 ) then
				ex.stmts(d) = NULL
				astDelTree( s )
				changed = TRUE
				continue for
			end if

			if( (uses > 1) and (hCountNodes( e ) > INLINE_MAXARGNODES) ) then
				continue for
			end if

			'' O constantă (plierea ei în operatori, vezi hInlineCall()) și, pe x87, o valoare
			'' float calculată (rotunjirea la tipul temporarului) se pun doar ca operand drept
			'' întreg al unei atribuiri de același tip.
			if( astIsCONST( e ) or (x87 and (hIsExactFloat( e ) = FALSE)) ) then
				if( uses <> 1 ) then
					continue for
				end if
				u = ex.stmts(last)
				if( u->class <> AST_NODECLASS_ASSIGN ) then
					continue for
				end if
				if( u->r->class <> AST_NODECLASS_VAR ) then
					continue for
				end if
				if( u->r->sym <> t ) then
					continue for
				end if
				if( typeGetDtAndPtrOnly( u->l->dtype ) <> typeGetDtAndPtrOnly( symbGetType( t ) ) ) then
					continue for
				end if
			end if

			scope
				dim as INLINE_SET r
				hCollectReads( e, r, FALSE )
				for k as integer = d + 1 to last
					if( ex.stmts(k) = NULL ) then
						continue for
					end if
					dim as INLINE_SET w
					hCollectWrites( ex.stmts(k), w )
					if( hClobbers( ex, w, r ) ) then
						ok = FALSE
						exit for
					end if
				next
			end scope
			if( ok = FALSE ) then
				continue for
			end if

			for j as integer = d + 1 to last
				if( ex.stmts(j) ) then
					ex.stmts(j) = hReplaceTemp( ex.stmts(j), t, e )
				end if
			next
			ex.stmts(d) = NULL
			astDelTree( s )
			changed = TRUE
		next
	loop while( changed and (passes < 8) )
end sub

'' Golirea unui câmp (prologul constructorului) urmată de o atribuire care acoperă exact
'' aceeași memorie, fără nicio citire a ei între ele, e inutilă.
private sub hDropDeadClears( byref ex as INLINE_EXPAND )
	dim as ASTNODE ptr s = any, u = any
	dim as FBSYMBOL ptr bsym = any, b2 = any
	dim as longint ofs = any, o2 = any, bytes = any
	dim as integer known = any, k2 = any

	for k as integer = 0 to ex.nstmts - 1
		s = ex.stmts(k)
		if( s = NULL ) then
			continue for
		end if
		if( (s->class <> AST_NODECLASS_MEM) orelse (s->mem.op <> AST_OP_MEMFILL) ) then
			continue for
		end if
		if( astIsCONST( s->r ) = FALSE ) then
			continue for
		end if
		bytes = astConstGetInt( s->r )

		ofs = 0
		known = TRUE
		bsym = hMemDstSym( s->l, ofs, known )
		if( (bsym = NULL) or (known = FALSE) ) then
			continue for
		end if

		for j as integer = k + 1 to ex.nstmts - 1
			u = ex.stmts(j)
			if( u = NULL ) then
				continue for
			end if

			dim as INLINE_SET r
			if( u->class = AST_NODECLASS_ASSIGN ) then
				hCollectReads( u, r, FALSE )
				if( hSetHas( r, bsym ) or r.unknown ) then
					exit for
				end if

				o2 = 0
				k2 = TRUE
				b2 = hLvalBase( u->l, o2, k2 )
				if( (b2 = bsym) and k2 and (o2 = ofs) ) then
					if( (typeGetDtAndPtrOnly( u->l->dtype ) <> FB_DATATYPE_STRUCT) andalso _
					    (symbCalcLen( u->l->dtype, u->l->subtype ) = bytes) ) then
						ex.stmts(k) = NULL
						astDelTree( s )
						exit for
					end if
				end if
			else
				hCollectReads( u, r, FALSE )
				if( hSetHas( r, bsym ) or r.unknown ) then
					exit for
				end if
			end if
		next
	next
end sub

'' VAR(substitutul rezultatului) -> @tmpres
private function hSubstResult _
	( _
		byval n as ASTNODE ptr, _
		byval resph as FBSYMBOL ptr, _
		byval tmpres as FBSYMBOL ptr _
	) as ASTNODE ptr

	if( n = NULL ) then
		return NULL
	end if

	if( (n->class = AST_NODECLASS_VAR) andalso (n->sym = resph) ) then
		astDelNode( n )
		return astNewADDROF( astNewVAR( tmpres ) )
	end if

	n->l = hSubstResult( n->l, resph, tmpres )
	n->r = hSubstResult( n->r, resph, tmpres )

	function = n
end function

private sub hReplaceSym _
	( _
		byval n as ASTNODE ptr, _
		byval oldsym as FBSYMBOL ptr, _
		byval newsym as FBSYMBOL ptr _
	)

	if( n = NULL ) then
		exit sub
	end if
	select case( n->class )
	case AST_NODECLASS_VAR, AST_NODECLASS_IDX
		if( n->sym = oldsym ) then
			n->sym = newsym
		end if
	end select
	hReplaceSym( n->l, oldsym, newsym )
	hReplaceSym( n->r, oldsym, newsym )
end sub

'' adresa unei variabile (fără index sau pointer pe drum): nu se schimbă în corp
private function hIsConstAddr( byval a as ASTNODE ptr ) as integer
	function = FALSE
	if( a = NULL ) then
		exit function
	end if
	if( a->class <> AST_NODECLASS_ADDROF ) then
		exit function
	end if
	a = a->l
	while( a )
		select case( a->class )
		case AST_NODECLASS_FIELD
			a = a->l
		case AST_NODECLASS_VAR
			return TRUE
		case else
			exit function
		end select
	wend
end function

private function hInlineStmtCall( byval n as ASTNODE ptr ) as ASTNODE ptr
	dim as FBSYMBOL ptr proc = n->sym, tmp = any, tmpres = any
	dim as FBSYMBOL ptr ptr phs = any
	dim as ASTNODE ptr body = any, arg = any, a = any, purepre = NULL, res = NULL
	dim as integer uses = any, lastfx = any, idx = any, dtype = any
	dim as FBSYMBOL ptr subtype = any
	dim as INLINE_ARGKIND pin = any
	dim as INLINE_EXPAND ptr ex = any

	function = n

	if( n->l <> NULL ) then
		exit function
	end if
	if( proc->proc.ext = NULL ) then
		exit function
	end if
	if( proc->proc.ext->inlinestmt = NULL ) then
		exit function
	end if
	if( (n->call.profbegin <> NULL) or (n->call.strtail <> NULL) ) then
		exit function
	end if
	tmpres = n->call.tmpres
	if( proc->proc.ext->inlineres <> NULL ) then
		if( tmpres = NULL ) then
			exit function
		end if
	else
		'' SUB: doar ca instrucțiune
		if( (tmpres <> NULL) or (astGetDataType( n ) <> FB_DATATYPE_VOID) ) then
			exit function
		end if
	end if

	ex = xcallocate( sizeof( INLINE_EXPAND ) )

	body = astCloneTree( proc->proc.ext->inlinestmt )

	'' temporarele șablonului -> temporare noi
	phs = proc->proc.ext->inlinetmps
	while( *phs )
		tmp = hNewFreshTemp( *ex, (*phs)->typ, (*phs)->subtype )
		hReplaceSym( body, *phs, tmp )
		phs += 1
	wend

	if( proc->proc.ext->inlineres ) then
		body = hSubstResult( body, proc->proc.ext->inlineres, tmpres )
	end if

	'' Argumentele, în ordinea de push. Cele cu efecte se evaluează în temporare (după
	'' instrucțiunile scoase din ele); cele fără efecte, tot în temporare, puse la locul
	'' lor de evaluare (vezi hArgOrder()): în ordine dacă backend-ul le citește înaintea
	'' unui argument cu efecte, altfel după toate efectele.
	'' hForwardTemps() le pune apoi înapoi în corp unde e sigur.
	lastfx = hLastEffectsArg( n )
	idx = 0
	arg = n->r
	while( arg )
		if( symbGetParamMode( arg->sym ) = FB_PARAMMODE_BYREF ) then
			arg->l = hStripPtrConvs( arg->l )
			hExpandAdd( *ex, hHoistStmts( arg->l ) )
			arg->l = hStripPtrConvs( arg->l )
		else
			hExpandAdd( *ex, hHoistStmts( arg->l ) )
		end if
		a = arg->l

		uses = hCountUses( body, arg->sym )
		tmp = NULL
		if( hHasEffects( a ) ) then
			tmp = hNewFreshTemp( *ex, astGetFullType( a ), astGetSubtype( a ) )
			hExpandAdd( *ex, astNewASSIGN( astNewVAR( tmp ), a, AST_OPOPT_ISINI or AST_OPOPT_DONTCHKPTR ) )
			arg->l = NULL
		elseif( (uses > 0) and (hIsConstAddr( a ) = FALSE) ) then
			pin = hArgPin( a, idx, lastfx )
			if( pin = INLINE_ARGKIND_ADDR ) then
				'' gas64: adresa la locul ei, valoarea citită abia la folosire
				dtype = astGetFullType( a )
				subtype = astGetSubtype( a )
				tmp = hNewFreshTemp( *ex, typeAddrOf( dtype ), subtype )
				hExpandAdd( *ex, astNewASSIGN( astNewVAR( tmp ), astNewADDROF( a ), _
				                               AST_OPOPT_ISINI or AST_OPOPT_DONTCHKPTR ) )
				arg->l = NULL
				a = astNewDEREF( astNewVAR( tmp ), dtype, subtype )
				body = hSubstParam( body, arg->sym, a, NULL )
				astDelTree( a )
				uses = 0
			else
				tmp = hNewFreshTemp( *ex, astGetFullType( a ), astGetSubtype( a ) )
				a = astNewASSIGN( astNewVAR( tmp ), a, AST_OPOPT_ISINI or AST_OPOPT_DONTCHKPTR )
				if( pin = INLINE_ARGKIND_EARLY ) then
					hExpandAdd( *ex, a )
				else
					purepre = astNewLINK( purepre, a, AST_LINK_RETURN_NONE )
				end if
				a = NULL
				arg->l = NULL
			end if
		end if

		if( uses > 0 ) then
			body = hSubstParam( body, arg->sym, a, tmp )
		end if

		idx += 1
		arg = arg->r
	wend
	hExpandAdd( *ex, purepre )

	'' ca în astLoadCALL(): tmpres fără constructor se golește înainte de corp
	if( tmpres <> NULL ) then
		if( symbHasCtor( tmpres ) = FALSE ) then
			hExpandAdd( *ex, astBuildTempVarClear( tmpres ) )
		end if
	end if

	hExpandAdd( *ex, body )

	if( ex->overflow = FALSE ) then
		hForwardTemps( *ex )
		hDropDeadClears( *ex )
	end if

	for i as integer = 0 to ex->nstmts - 1
		res = astNewLINK( res, ex->stmts(i), AST_LINK_RETURN_NONE )
	next
	deallocate( ex )

	if( res = NULL ) then
		res = astNewNOP( )
	end if

	if( astGetDataType( n ) <> FB_DATATYPE_VOID ) then
		res = astNewLINK( res, astNewVAR( tmpres, 0, astGetFullType( n ), astGetSubtype( n ) ), AST_LINK_RETURN_RIGHT )
	end if

	astDelTree( n )

	function = res
end function

private function hInlineCall( byval n as ASTNODE ptr ) as ASTNODE ptr
	dim as FBSYMBOL ptr proc = n->sym, tmp = any
	dim as ASTNODE ptr expr = any, pre = NULL, post = NULL, arg = any, a = any
	dim as integer uses = any, noconstfold = any, hasconst = FALSE, x87 = hIsX87( )
	dim as integer lastfx = any, idx = any, dtype = any
	dim as FBSYMBOL ptr subtype = any
	dim as INLINE_ARGKIND pin = any

	function = n

	'' apel prin pointer (inclusiv metode virtuale)
	if( n->l <> NULL ) then
		exit function
	end if
	if( proc->proc.ext = NULL ) then
		exit function
	end if
	if( proc->proc.ext->inlinetpl = NULL ) then
		exit function
	end if
	if( (n->call.profbegin <> NULL) or (n->call.strtail <> NULL) or (n->call.tmpres <> NULL) ) then
		exit function
	end if
	if( astGetDataType( n ) = FB_DATATYPE_VOID ) then
		exit function
	end if

	expr = astCloneTree( proc->proc.ext->inlinetpl )
	noconstfold = hHasRiskyConstOp( expr ) orelse hHasFloat( expr )

	'' Un argument fără efecte citit de backend înaintea unui argument cu efecte se fixează
	'' într-un temporar la locul lui (vezi hArgOrder(), hArgPin()).
	lastfx = hLastEffectsArg( n )

	'' ARG-urile sunt în ordinea de push a fbc, deci temporarele din `pre` păstrează ordinea
	'' de evaluare a argumentelor cu efecte; celelalte temporare (`post`) vin după toate.
	'' O constantă se substituie (și se pliază) doar într-un corp fără virgulă mobilă și
	'' fără operatori riscanți: plierea float la compilare (double, sin() din biblioteca
	'' C) poate diferi în ultimul bit de calculul funcției la rulare (x87: 80 de biți).
	idx = 0
	arg = n->r
	while( arg )
		'' byref: CONV(ptr, ADDROF(x)) fără conversie -> ADDROF(x), ca DEREF(ADDROF(x)) să
		'' poată fi pliat de optimizator; tipul accesului îl dă DEREF-ul din șablon.
		'' (la byval cast-ul rămâne: long -> ulong schimbă semnul unei comparații)
		if( symbGetParamMode( arg->sym ) = FB_PARAMMODE_BYREF ) then
			arg->l = hStripPtrConvs( arg->l )
			'' instrucțiunile unui inline din argument (UDT întors pe stivă) merg în față
			pre = astNewLINK( pre, hHoistStmts( arg->l ), AST_LINK_RETURN_NONE )
			arg->l = hStripPtrConvs( arg->l )
		else
			pre = astNewLINK( pre, hHoistStmts( arg->l ), AST_LINK_RETURN_NONE )
		end if
		a = arg->l

		uses = hCountUses( expr, arg->sym )
		tmp = NULL
		pin = INLINE_ARGKIND_LATE
		if( (uses > 0) andalso (hHasEffects( a ) = FALSE) ) then
			pin = hArgPin( a, idx, lastfx )
		end if
		if( pin = INLINE_ARGKIND_ADDR ) then
			'' gas64: adresa la locul ei, valoarea citită abia în corp
			dtype = astGetFullType( a )
			subtype = astGetSubtype( a )
			tmp = symbAddTempVar( typeAddrOf( dtype ), subtype )
			pre = astNewLINK( pre, _
			                  astNewASSIGN( astNewVAR( tmp ), astNewADDROF( a ), AST_OPOPT_ISINI or AST_OPOPT_DONTCHKPTR ), _
			                  AST_LINK_RETURN_NONE )
			arg->l = NULL
			a = astNewDEREF( astNewVAR( tmp ), dtype, subtype )
			expr = hSubstParam( expr, arg->sym, a, NULL )
			astDelTree( a )
			tmp = NULL
			uses = 0
		elseif( hHasEffects( a ) or (pin = INLINE_ARGKIND_EARLY) ) then
			tmp = symbAddTempVar( astGetFullType( a ), astGetSubtype( a ) )
			pre = astNewLINK( pre, _
			                  astNewASSIGN( astNewVAR( tmp ), a, AST_OPOPT_ISINI or AST_OPOPT_DONTCHKPTR ), _
			                  AST_LINK_RETURN_NONE )
			arg->l = NULL
		elseif( ((uses > 1) and (hCountNodes( a ) > INLINE_MAXARGNODES)) or _
		        (astIsCONST( a ) and noconstfold) or _
		        (x87 and (uses > 0) and (hIsExactFloat( a ) = FALSE)) ) then
			'' fără efecte: după toate argumentele cu efecte (pe C acolo îl citește apelul real)
			tmp = symbAddTempVar( astGetFullType( a ), astGetSubtype( a ) )
			post = astNewLINK( post, _
			                   astNewASSIGN( astNewVAR( tmp ), a, AST_OPOPT_ISINI or AST_OPOPT_DONTCHKPTR ), _
			                   AST_LINK_RETURN_NONE )
			arg->l = NULL
		end if

		if( uses > 0 ) then
			expr = hSubstParam( expr, arg->sym, a, tmp )
			if( (tmp = NULL) andalso astIsCONST( a ) ) then
				hasconst = TRUE
			end if
		end if

		idx += 1
		arg = arg->r
	wend

	astDelTree( n )

	if( hasconst ) then
		astBeginHideWarnings( )
		expr = hRefoldConsts( expr )
		astEndHideWarnings( )
	end if

	'' Rezultat complet constant (și `return 5` fără parametri): nodul părinte din apelant
	'' (BOP, BRANCH, IIF...) a fost construit în jurul unui CALL și nu mai e pliat, iar
	'' backend-urile nu acceptă doi operanzi imediați (gas64: `cmp imm, imm`).
	'' Constanta trece printr-un temporar.
	'' Pe x87, un rezultat float calculat trece și el prin memorie (vezi hIsX87()).
	if( astIsCONST( expr ) or (x87 and (hIsExactFloat( expr ) = FALSE)) ) then
		expr = hViaTemp( expr )
	end if

	pre = astNewLINK( pre, post, AST_LINK_RETURN_NONE )
	function = astNewLINK( pre, expr, AST_LINK_RETURN_RIGHT )
end function

private function hInlineTree( byval n as ASTNODE ptr ) as ASTNODE ptr
	if( n = NULL ) then
		return NULL
	end if

	n->l = hInlineTree( n->l )
	n->r = hInlineTree( n->r )

	if( n->class = AST_NODECLASS_CALL ) then
		if( (n->l = NULL) andalso (n->sym <> NULL) andalso (n->sym->proc.ext <> NULL) ) then
			if( n->sym->proc.ext->inlinestmt <> NULL ) then
				return hInlineStmtCall( n )
			end if
		end if
		n = hInlineCall( n )
	end if

	function = n
end function

'' Apelat din astUpdate() pe fiecare instrucțiune, înainte de optimizări.
function astInlineCalls( byval n as ASTNODE ptr ) as ASTNODE ptr
	if( n = NULL ) then
		return NULL
	end if

	if( astInlineIsEnabled( ) = FALSE ) then
		return n
	end if

	inl_root = n

	'' Un apel de funcție-expresie folosit ca instrucțiune (rezultat ignorat) rămâne apel:
	'' o expresie pură singură n-ar avea ce să emită. Un SUB / constructor devine lista
	'' instrucțiunilor lui.
	n->l = hInlineTree( n->l )
	n->r = hInlineTree( n->r )

	if( n->class = AST_NODECLASS_CALL ) then
		if( (n->l = NULL) andalso (n->sym <> NULL) andalso (n->sym->proc.ext <> NULL) ) then
			if( n->sym->proc.ext->inlinestmt <> NULL ) then
				n = hInlineStmtCall( n )
			end if
		end if
	end if

	inl_root = NULL

	function = n
end function
