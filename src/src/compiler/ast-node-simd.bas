'' Operatorii tipurilor SIMD built-in: __m128 (4 x single), __m128d (2 x double),
'' __m128i (4 x long), iar pe AVX __m256 (8 x single) și __m256d (4 x double).
''
'' Tipurile sunt UDT-uri obișnuite de 16/32 bytes (symbCompSimdInit), deci ABI-ul,
'' atribuirea, byval/byref și return-ul merg pe căile UDT existente. Aici se
'' interceptează doar operatorii, înaintea căutării de operatori supraîncărcați:
''
''     a op= b   ->  SIMD( op, @a, @b )
''     a op b    ->  LINK( SIMD( MOV, @tmp, @a ); SIMD( op, @tmp, @b ); tmp )
''     -a        ->  LINK( SIMD( NEG, @tmp, @a ); tmp )
''     a = b     ->  comparații lane cu lane, legate cu andalso (<>: orelse)
''
'' Un operand scalar numeric (v * 2) e pus într-un temporar de tipul lane-ului
'' și nodul SIMD îl citește ca scalar (AST_SIMD_SCALAR), multiplicându-l pe
'' lane-uri în registru.
''
'' Nodul SIMD (AST_OP_SIMD, clasa MEM) e emis direct ca instrucțiuni SSE de
'' gas64 și ca extensii vectoriale gcc de backend-ul C. Backend-urile fără
'' suport (gas pe 32 de biți, llvm) primesc în loc aceeași operație desfăcută
'' lane cu lane, cu operatorii scalari obișnuiți: același rezultat, fără SIMD.

#include once "fb.bi"
#include once "fbint.bi"
#include once "ir.bi"
#include once "ast.bi"

function astSimdKind _
	( _
		byval dtype as integer, _
		byval subtype as FBSYMBOL ptr _
	) as integer

	function = AST_SIMD_KIND_NONE

	if( typeGetDtAndPtrOnly( dtype ) <> FB_DATATYPE_STRUCT ) then
		exit function
	end if

	if( subtype = NULL ) then
		exit function
	end if

	if( subtype = symb.simd.m128 ) then
		function = AST_SIMD_KIND_M128
	elseif( subtype = symb.simd.m128d ) then
		function = AST_SIMD_KIND_M128D
	elseif( subtype = symb.simd.m128i ) then
		function = AST_SIMD_KIND_M128I
	elseif( subtype = symb.simd.m256 ) then
		function = AST_SIMD_KIND_M256
	elseif( subtype = symb.simd.m256d ) then
		function = AST_SIMD_KIND_M256D
	end if

end function

private function hKindOf( byval n as ASTNODE ptr ) as integer
	function = astSimdKind( astGetFullType( n ), astGetSubtype( n ) )
end function

private function hKindSubtype( byval kind as integer ) as FBSYMBOL ptr
	select case( kind )
	case AST_SIMD_KIND_M128
		function = symb.simd.m128
	case AST_SIMD_KIND_M128D
		function = symb.simd.m128d
	case AST_SIMD_KIND_M256
		function = symb.simd.m256
	case AST_SIMD_KIND_M256D
		function = symb.simd.m256d
	case else
		function = symb.simd.m128i
	end select
end function

private sub hLaneInfo _
	( _
		byval kind as integer, _
		byref lanedtype as integer, _
		byref lanes as integer _
	)

	select case( kind )
	case AST_SIMD_KIND_M128
		lanedtype = FB_DATATYPE_SINGLE
		lanes = 4
	case AST_SIMD_KIND_M128D
		lanedtype = FB_DATATYPE_DOUBLE
		lanes = 2
	case AST_SIMD_KIND_M256
		lanedtype = FB_DATATYPE_SINGLE
		lanes = 8
	case AST_SIMD_KIND_M256D
		lanedtype = FB_DATATYPE_DOUBLE
		lanes = 4
	case else
		lanedtype = FB_DATATYPE_LONG
		lanes = 4
	end select

end sub

'' Doar gas64 și backend-urile C știu să emită AST_OP_SIMD.
private function hBackendHasSimd( ) as integer
	select case( env.clopt.backend )
	case FB_BACKEND_GAS64, FB_BACKEND_GCC, FB_BACKEND_CLANG
		function = TRUE
	case else
		function = FALSE
	end select
end function

'' Operația vectorială pentru un operator FB, sau -1 dacă tipul nu o are.
'' (__m128i: fără * și /, pentru că SSE2 nu are înmulțire pe 32 de biți
'' întregi și nici împărțire întreagă.)
private function hSimdOp( byval kind as integer, byval op as integer ) as integer
	function = -1

	select case( op )
	case AST_OP_ADD
		function = AST_SIMD_OP_ADD
	case AST_OP_SUB
		function = AST_SIMD_OP_SUB
	case AST_OP_MUL
		if( kind <> AST_SIMD_KIND_M128I ) then
			function = AST_SIMD_OP_MUL
		end if
	case AST_OP_DIV
		if( kind <> AST_SIMD_KIND_M128I ) then
			function = AST_SIMD_OP_DIV
		end if
	case AST_OP_AND
		if( kind = AST_SIMD_KIND_M128I ) then
			function = AST_SIMD_OP_AND
		end if
	case AST_OP_OR
		if( kind = AST_SIMD_KIND_M128I ) then
			function = AST_SIMD_OP_OR
		end if
	case AST_OP_XOR
		if( kind = AST_SIMD_KIND_M128I ) then
			function = AST_SIMD_OP_XOR
		end if
	end select

end function

'' Operatorul scalar folosit pe fiecare lane când backend-ul nu are SIMD.
private function hScalarOp( byval sop as integer ) as integer
	select case( sop )
	case AST_SIMD_OP_ADD
		function = AST_OP_ADD
	case AST_SIMD_OP_SUB
		function = AST_OP_SUB
	case AST_SIMD_OP_MUL
		function = AST_OP_MUL
	case AST_SIMD_OP_DIV
		function = AST_OP_DIV
	case AST_SIMD_OP_AND
		function = AST_OP_AND
	case AST_SIMD_OP_OR
		function = AST_OP_OR
	case else
		function = AST_OP_XOR
	end select
end function

'' Un scalar care poate fi multiplicat pe lane-uri.
private function hIsScalar( byval n as ASTNODE ptr ) as integer
	select case( typeGetDtAndPtrOnly( astGetFullType( n ) ) )
	case FB_DATATYPE_BYTE, FB_DATATYPE_UBYTE, FB_DATATYPE_SHORT, FB_DATATYPE_USHORT, _
	     FB_DATATYPE_INTEGER, FB_DATATYPE_UINT, FB_DATATYPE_ENUM, _
	     FB_DATATYPE_LONG, FB_DATATYPE_ULONG, FB_DATATYPE_LONGINT, FB_DATATYPE_ULONGINT, _
	     FB_DATATYPE_SINGLE, FB_DATATYPE_DOUBLE
		function = TRUE
	case else
		function = FALSE
	end select
end function

'' Un lvalue la care se poate lua adresa direct, fără temporar.
private function hIsLvalue( byval n as ASTNODE ptr ) as integer
	select case( n->class )
	case AST_NODECLASS_VAR, AST_NODECLASS_IDX, AST_NODECLASS_DEREF
		function = TRUE
	case AST_NODECLASS_FIELD
		function = (not astIsBITFIELD( n ))
	case else
		function = FALSE
	end select
end function

'' Rezultatul unei operații SIMD construite aici: LINK( ..., VAR tmp ), unde
'' ultimul nod din stânga e chiar nodul AST_OP_SIMD. Temporarul e al nostru și
'' nu mai e referit nicăieri, deci poate fi refolosit ca destinație: a+b+c
'' devine tmp = a; tmp += b; tmp += c, fără o copie în plus pe operație.
private function hIsSimdResult( byval n as ASTNODE ptr ) as integer
	dim as ASTNODE ptr body = any

	function = FALSE

	if( n->class <> AST_NODECLASS_LINK ) then
		exit function
	end if
	if( n->link.ret <> AST_LINK_RETURN_RIGHT ) then
		exit function
	end if
	if( n->r->class <> AST_NODECLASS_VAR ) then
		exit function
	end if
	if( symbIsTemp( n->r->sym ) = FALSE ) then
		exit function
	end if
	if( n->r->var_.ofs <> 0 ) then
		exit function
	end if

	body = n->l
	if( body = NULL ) then
		exit function
	end if
	if( body->class = AST_NODECLASS_LINK ) then
		body = body->r
		if( body = NULL ) then
			exit function
		end if
	end if

	if( body->class = AST_NODECLASS_MEM ) then
		function = (body->mem.op = AST_OP_SIMD)
	end if

end function

'' Întoarce un lvalue cu aceeași valoare ca n; codul care trebuie rulat înainte
'' (calculul lui n, copierea într-un temporar) e adăugat la pre.
private function hToLvalue _
	( _
		byval n as ASTNODE ptr, _
		byref pre as ASTNODE ptr _
	) as ASTNODE ptr

	dim as FBSYMBOL ptr tmp = any
	dim as ASTNODE ptr r = any

	if( hIsLvalue( n ) ) then
		return n
	end if

	if( hIsSimdResult( n ) ) then
		pre = astNewLINK( pre, n->l, AST_LINK_RETURN_NONE )
		r = n->r
		astDelNode( n )
		return r
	end if

	tmp = symbAddTempVar( FB_DATATYPE_STRUCT, astGetSubtype( n ) )
	pre = astNewLINK( pre, astBuildVarAssign( tmp, n, AST_OPOPT_ISINI ), AST_LINK_RETURN_NONE )
	function = astNewVAR( tmp )

end function

'' Un scalar convertit la tipul lane-ului, într-un temporar (evaluat o dată).
private function hScalarTemp _
	( _
		byval kind as integer, _
		byval n as ASTNODE ptr, _
		byref pre as ASTNODE ptr _
	) as ASTNODE ptr

	dim as integer lanedtype = any, lanes = any
	dim as FBSYMBOL ptr s = any

	hLaneInfo( kind, lanedtype, lanes )

	s = symbAddTempVar( lanedtype )
	pre = astNewLINK( pre, astBuildVarAssign( s, astNewCONV( lanedtype, NULL, n ), AST_OPOPT_ISINI ), AST_LINK_RETURN_NONE )
	function = astNewVAR( s )

end function

'' [dst] = [dst] sop [src]; NEG: [dst] = -[src]; MOV: [dst] = [src].
'' dst și src sunt lvalue-uri; cu scalar = TRUE, src e un scalar de tipul
'' lane-ului, folosit pe toate lane-urile.
private function hApply _
	( _
		byval kind as integer, _
		byval sop as integer, _
		byval dst as ASTNODE ptr, _
		byval src as ASTNODE ptr, _
		byval scalar as integer _
	) as ASTNODE ptr

	dim as ASTNODE ptr n = any, tree = any, lane = any, rhs = any
	dim as integer lanedtype = any, lanes = any, ofs = any
	dim as FBSYMBOL ptr p = any, q = any

	if( hBackendHasSimd( ) ) then
		n = astNewNode( AST_NODECLASS_MEM, FB_DATATYPE_INVALID )
		n->mem.op = AST_OP_SIMD
		n->l = astNewADDROF( dst )
		n->r = astNewADDROF( src )
		n->mem.bytes = iif( astSimdKindIs256( kind ), 32, 16 )
		n->mem.fillchar = astSimdCode( kind, sop )
		if( scalar ) then
			n->mem.fillchar or= AST_SIMD_SCALAR
		end if
		return n
	end if

	'' fără SIMD: p = @dst; q = @src; apoi fiecare lane prin p/q
	hLaneInfo( kind, lanedtype, lanes )

	'' pointerii păstrează tipul complet al operanzilor (CONST inclus)
	p = symbAddTempVar( typeAddrOf( astGetFullType( dst ) ), astGetSubtype( dst ) )
	q = symbAddTempVar( typeAddrOf( astGetFullType( src ) ), astGetSubtype( src ) )
	tree = astNewASSIGN( astNewVAR( p ), astNewADDROF( dst ), AST_OPOPT_ISINI )
	tree = astNewLINK( tree, astNewASSIGN( astNewVAR( q ), astNewADDROF( src ), AST_OPOPT_ISINI ), AST_LINK_RETURN_NONE )

	for i as integer = 0 to lanes - 1
		ofs = i * typeGetSize( lanedtype )
		rhs = astNewDEREF( astNewVAR( q ), lanedtype, NULL, iif( scalar, 0, ofs ) )
		select case( sop )
		case AST_SIMD_OP_MOV
			lane = rhs
		case AST_SIMD_OP_NEG
			lane = astNewUOP( AST_OP_NEG, rhs )
		case else
			lane = astNewBOP( hScalarOp( sop ), astNewDEREF( astNewVAR( p ), lanedtype, NULL, ofs ), rhs )
		end select
		lane = astNewASSIGN( astNewDEREF( astNewVAR( p ), lanedtype, NULL, ofs ), lane )
		tree = astNewLINK( tree, lane, AST_LINK_RETURN_NONE )
	next

	function = tree

end function

'' Un temporar nou, al nostru, care primește valoarea vectorului sau scalarului
'' n; devine destinația operației. Un rezultat SIMD precedent e refolosit, un
'' rezultat de apel e deja într-un temporar nou.
private function hNewDest _
	( _
		byval kind as integer, _
		byval n as ASTNODE ptr, _
		byref pre as ASTNODE ptr _
	) as ASTNODE ptr

	dim as FBSYMBOL ptr tmp = any
	dim as ASTNODE ptr s = any

	if( hKindOf( n ) = AST_SIMD_KIND_NONE ) then
		s = hScalarTemp( kind, n, pre )
		tmp = symbAddTempVar( FB_DATATYPE_STRUCT, hKindSubtype( kind ) )
		pre = astNewLINK( pre, hApply( kind, AST_SIMD_OP_MOV, astNewVAR( tmp ), s, TRUE ), AST_LINK_RETURN_NONE )
		return astNewVAR( tmp )
	end if

	if( hIsLvalue( n ) = FALSE ) then
		return hToLvalue( n, pre )
	end if

	'' copiere vectorială dintr-o bucată; o copiere UDT obișnuită (2/4 x 8 bytes)
	'' urmată de citirea vectorului ar bloca store forwarding-ul
	tmp = symbAddTempVar( FB_DATATYPE_STRUCT, hKindSubtype( kind ) )
	pre = astNewLINK( pre, hApply( kind, AST_SIMD_OP_MOV, astNewVAR( tmp ), n, FALSE ), AST_LINK_RETURN_NONE )
	function = astNewVAR( tmp )

end function

'' a = b / a <> b: toate lane-urile egale / cel puțin unul diferit, ca la scalari
'' (un NaN e diferit de orice, inclusiv de el însuși). Un scalar e comparat cu
'' fiecare lane.
private function hCompare _
	( _
		byval kind as integer, _
		byval op as integer, _
		byval l as ASTNODE ptr, _
		byval r as ASTNODE ptr _
	) as ASTNODE ptr

	dim as ASTNODE ptr pre = any, res = any, lane = any
	dim as integer lanedtype = any, lanes = any, ofs = any
	dim as integer lscalar = any, rscalar = any
	dim as FBSYMBOL ptr p = any, q = any

	hLaneInfo( kind, lanedtype, lanes )

	pre = NULL
	lscalar = (hKindOf( l ) = AST_SIMD_KIND_NONE)
	rscalar = (hKindOf( r ) = AST_SIMD_KIND_NONE)
	if( lscalar ) then
		l = hScalarTemp( kind, l, pre )
	else
		l = hToLvalue( l, pre )
	end if
	if( rscalar ) then
		r = hScalarTemp( kind, r, pre )
	else
		r = hToLvalue( r, pre )
	end if

	p = symbAddTempVar( typeAddrOf( astGetFullType( l ) ), astGetSubtype( l ) )
	q = symbAddTempVar( typeAddrOf( astGetFullType( r ) ), astGetSubtype( r ) )
	pre = astNewLINK( pre, astNewASSIGN( astNewVAR( p ), astNewADDROF( l ), AST_OPOPT_ISINI ), AST_LINK_RETURN_NONE )
	pre = astNewLINK( pre, astNewASSIGN( astNewVAR( q ), astNewADDROF( r ), AST_OPOPT_ISINI ), AST_LINK_RETURN_NONE )

	res = NULL
	for i as integer = 0 to lanes - 1
		ofs = i * typeGetSize( lanedtype )
		lane = astNewBOP( op, astNewDEREF( astNewVAR( p ), lanedtype, NULL, iif( lscalar, 0, ofs ) ), _
		                      astNewDEREF( astNewVAR( q ), lanedtype, NULL, iif( rscalar, 0, ofs ) ) )
		if( res = NULL ) then
			res = lane
		else
			res = astNewBOP( iif( op = AST_OP_EQ, AST_OP_ANDALSO, AST_OP_ORELSE ), res, lane )
		end if
	next

	function = astNewLINK( pre, res, AST_LINK_RETURN_RIGHT )

end function

function astNewSimdBOP _
	( _
		byval op as integer, _
		byval l as ASTNODE ptr, _
		byval r as ASTNODE ptr _
	) as ASTNODE ptr

	dim as integer lkind = any, rkind = any, kind = any, sop = any, scalar = any
	dim as ASTNODE ptr pre = any, dst = any, src = any
	dim as FBSYMBOL ptr tmp = any

	function = NULL

	lkind = hKindOf( l )
	rkind = hKindOf( r )

	if( (lkind = AST_SIMD_KIND_NONE) and (rkind = AST_SIMD_KIND_NONE) ) then
		exit function
	end if

	'' doi vectori de tipuri diferite: lăsat căii obișnuite (eroare)
	if( (lkind <> AST_SIMD_KIND_NONE) and (rkind <> AST_SIMD_KIND_NONE) and (lkind <> rkind) ) then
		exit function
	end if

	kind = iif( lkind <> AST_SIMD_KIND_NONE, lkind, rkind )

	'' celălalt operand, dacă nu e vector, trebuie să fie un scalar numeric
	if( lkind = AST_SIMD_KIND_NONE ) then
		if( hIsScalar( l ) = FALSE ) then
			exit function
		end if
	end if
	if( rkind = AST_SIMD_KIND_NONE ) then
		if( hIsScalar( r ) = FALSE ) then
			exit function
		end if
	end if

	select case( op )
	case AST_OP_EQ, AST_OP_NE
		return hCompare( kind, op, l, r )
	end select

	sop = hSimdOp( kind, op )
	if( sop < 0 ) then
		exit function
	end if

	'' destinația: un temporar cu valoarea lui l (sau chiar temporarul
	'' rezultat al operației precedente, la a+b+c)
	pre = NULL
	dst = hNewDest( kind, l, pre )

	scalar = (rkind = AST_SIMD_KIND_NONE)
	if( scalar ) then
		src = hScalarTemp( kind, r, pre )
	else
		src = hToLvalue( r, pre )
	end if

	tmp = dst->sym
	pre = astNewLINK( pre, hApply( kind, sop, dst, src, scalar ), AST_LINK_RETURN_NONE )
	function = astNewLINK( pre, astNewVAR( tmp ), AST_LINK_RETURN_RIGHT )

end function

function astNewSimdSelfBOP _
	( _
		byval op as integer, _
		byval l as ASTNODE ptr, _
		byval r as ASTNODE ptr _
	) as ASTNODE ptr

	dim as integer kind = any, rkind = any, sop = any, scalar = any
	dim as ASTNODE ptr pre = any, src = any

	function = NULL

	kind = hKindOf( l )
	if( kind = AST_SIMD_KIND_NONE ) then
		exit function
	end if

	'' CONST sau ceva fără adresă: calea obișnuită (l = l op r, sau eroarea ei)
	if( typeIsConst( astGetFullType( l ) ) ) then
		exit function
	end if
	if( hIsLvalue( l ) = FALSE ) then
		exit function
	end if

	rkind = hKindOf( r )
	if( rkind = AST_SIMD_KIND_NONE ) then
		if( hIsScalar( r ) = FALSE ) then
			exit function
		end if
	elseif( rkind <> kind ) then
		exit function
	end if

	sop = hSimdOp( kind, astGetOpSelfVer( op ) )
	if( sop < 0 ) then
		exit function
	end if

	pre = NULL
	scalar = (rkind = AST_SIMD_KIND_NONE)
	if( scalar ) then
		src = hScalarTemp( kind, r, pre )
	else
		src = hToLvalue( r, pre )
	end if
	function = astNewLINK( pre, hApply( kind, sop, l, src, scalar ), AST_LINK_RETURN_NONE )

end function

function astNewSimdUOP _
	( _
		byval op as integer, _
		byval o as ASTNODE ptr _
	) as ASTNODE ptr

	dim as integer kind = any
	dim as ASTNODE ptr pre = any, src = any
	dim as FBSYMBOL ptr tmp = any

	function = NULL

	kind = hKindOf( o )
	if( kind = AST_SIMD_KIND_NONE ) then
		exit function
	end if

	select case( op )
	case AST_OP_PLUS
		return o
	case AST_OP_NEG
	case else
		exit function
	end select

	'' NEG scrie [dst] = -[src]: dintr-un lvalue direct într-un temporar nou,
	'' fără copie; altfel pe loc, în temporarul care ține deja valoarea
	pre = NULL
	if( hIsLvalue( o ) ) then
		src = o
		tmp = symbAddTempVar( FB_DATATYPE_STRUCT, hKindSubtype( kind ) )
	else
		src = hToLvalue( o, pre )
		tmp = src->sym
	end if

	pre = astNewLINK( pre, hApply( kind, AST_SIMD_OP_NEG, astNewVAR( tmp ), src, FALSE ), AST_LINK_RETURN_NONE )
	function = astNewLINK( pre, astNewVAR( tmp ), AST_LINK_RETURN_RIGHT )

end function


'' l = r între vectori de același tip: copiere cu o singură instrucțiune de
'' 16/32 bytes. Copierea UDT obișnuită (2/4 x 8 bytes) urmată de citirea
'' vectorului cu movups/vmovups
'' blochează store forwarding-ul: acc = acc * w + v ar costa zeci de cicluri pe
'' iterație în gas64. Doar pentru un r lvalue sau rezultat SIMD; un apel scrie
'' oricum rezultatul direct în destinație.
function astNewSimdASSIGN _
	( _
		byval l as ASTNODE ptr, _
		byval r as ASTNODE ptr, _
		byval options as AST_OPOPT _
	) as ASTNODE ptr

	dim as integer kind = any
	dim as ASTNODE ptr pre = any, src = any

	function = NULL

	if( hBackendHasSimd( ) = FALSE ) then
		exit function
	end if

	kind = hKindOf( l )
	if( kind = AST_SIMD_KIND_NONE ) then
		exit function
	end if
	if( hKindOf( r ) <> kind ) then
		exit function
	end if

	'' CONST (în afara inițializării): calea obișnuită dă eroarea
	if( typeIsConst( astGetFullType( l ) ) and ((options and AST_OPOPT_ISINI) = 0) ) then
		exit function
	end if
	if( hIsLvalue( l ) = FALSE ) then
		exit function
	end if
	if( (hIsLvalue( r ) = FALSE) and (hIsSimdResult( r ) = FALSE) ) then
		exit function
	end if

	pre = NULL
	src = hToLvalue( r, pre )
	function = astNewLINK( pre, hApply( kind, AST_SIMD_OP_MOV, l, src, FALSE ), AST_LINK_RETURN_NONE )

end function
