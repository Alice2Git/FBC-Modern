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

	if( proc->proc.ext = NULL ) then
		exit sub
	end if

	'' rezultat scalar întors prin valoare
	if( symbIsReturnByRef( proc ) ) then
		exit sub
	end if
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

private function hInlineCall( byval n as ASTNODE ptr ) as ASTNODE ptr
	dim as FBSYMBOL ptr proc = n->sym, tmp = any
	dim as ASTNODE ptr expr = any, pre = NULL, arg = any, a = any
	dim as integer uses = any, noconstfold = any, hasconst = FALSE, x87 = hIsX87( )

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

	'' ARG-urile sunt în ordinea de push a fbc, deci temporarele păstrează ordinea de
	'' evaluare a argumentelor cu efecte.
	'' O constantă se substituie (și se pliază) doar într-un corp fără virgulă mobilă și
	'' fără operatori riscanți: plierea float la compilare (double, sin() din biblioteca
	'' C) poate diferi în ultimul bit de calculul funcției la rulare (x87: 80 de biți).
	arg = n->r
	while( arg )
		'' byref: CONV(ptr, ADDROF(x)) fără conversie -> ADDROF(x), ca DEREF(ADDROF(x)) să
		'' poată fi pliat de optimizator; tipul accesului îl dă DEREF-ul din șablon.
		'' (la byval cast-ul rămâne: long -> ulong schimbă semnul unei comparații)
		if( symbGetParamMode( arg->sym ) = FB_PARAMMODE_BYREF ) then
			arg->l = astRemoveNoConvCAST( arg->l )
		end if
		a = arg->l

		uses = hCountUses( expr, arg->sym )
		tmp = NULL
		if( astHasSideFx( a ) or _
		    ((uses > 1) and (hCountNodes( a ) > INLINE_MAXARGNODES)) or _
		    (astIsCONST( a ) and noconstfold) or _
		    (x87 and (uses > 0) and (hIsExactFloat( a ) = FALSE)) ) then
			tmp = symbAddTempVar( astGetFullType( a ), astGetSubtype( a ) )
			pre = astNewLINK( pre, _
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

	function = astNewLINK( pre, expr, AST_LINK_RETURN_RIGHT )
end function

private function hInlineTree( byval n as ASTNODE ptr ) as ASTNODE ptr
	if( n = NULL ) then
		return NULL
	end if

	n->l = hInlineTree( n->l )
	n->r = hInlineTree( n->r )

	if( n->class = AST_NODECLASS_CALL ) then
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

	'' un apel folosit ca instrucțiune (rezultat ignorat) rămâne apel: o expresie pură
	'' singură n-ar avea ce să emită
	n->l = hInlineTree( n->l )
	n->r = hInlineTree( n->r )

	function = n
end function
