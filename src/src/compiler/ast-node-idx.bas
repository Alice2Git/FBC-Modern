'' AST array index nodes
'' l = index expression; r = var expression
''
'' chng: sep/2004 written [v1ctor]


#include once "fb.bi"
#include once "fbint.bi"
#include once "ir.bi"
#include once "ast.bi"

function astNewIDX( byval var_ as ASTNODE ptr, byval idx as ASTNODE ptr ) as ASTNODE ptr
	assert( astIsVAR( var_ ) )

	'' alloc new node
	var n = astNewNode( AST_NODECLASS_IDX, var_->dtype, var_->subtype )

	n->l = idx
	n->r = var_
	n->sym = var_->sym
	n->idx.mult = 1
	n->idx.ofs = 0

	function = n
end function

function astLoadIDX( byval n as ASTNODE ptr ) as IRVREG ptr
	dim as ASTNODE ptr var_ = any, idx = any
	dim as IRVREG ptr vidx = any, vr = NULL
	dim as FBSYMBOL ptr s = any
	dim as longint ofs = any

	var_ = n->r
	if( var_ = NULL ) then
		return NULL
	end if

	idx = n->l
	if( idx <> NULL ) then
		vidx = astLoad( idx )
	else
		vidx = NULL
	end if

	if( ast.doemit ) then
		'' ofs * length + difference (non-base 0 indexes) + offset (UDT's offset)
		s = var_->sym

		symbSetIsAccessed( s )

		ofs = n->idx.ofs
		if( symbGetIsDynamic( s ) = FALSE ) then
			ofs += symbGetArrayDiff( s ) + symbGetOfs( s ) + var_->var_.ofs
		else
			s = NULL
		end if

		''gas64 win64: tablou EXTERN, adresat prin pointerul lui .refptr
		dim as IRVREG ptr vp = irGas64ExternAddr( s )

		if( vidx <> NULL ) then
			'' not a reg already? load
			if( irIsREG( vidx ) = FALSE ) then
				irEmitLOAD( vidx )
			end if

			if( vp ) then
				''adresa = vidx * mult + baza + ofs; rezultatele in registre noi,
				''vidx poate fi chiar variabila de indice
				dim as IRVREG ptr va = any
				if( n->idx.mult <> 1 ) then
					va = irAllocVreg( FB_DATATYPE_INTEGER, NULL )
					irEmitBOP( AST_OP_MUL, vidx, irAllocVrImm( FB_DATATYPE_INTEGER, NULL, n->idx.mult ), va, NULL, IR_EMITOPT_NONE )
					vidx = va
				end if
				va = irAllocVreg( FB_DATATYPE_INTEGER, NULL )
				irEmitBOP( AST_OP_ADD, vidx, vp, va, NULL, IR_EMITOPT_NONE )
				vr = irAllocVRIDX( astGetFullType( n ), n->subtype, NULL, ofs, 1, va )
			else
				vr = irAllocVRIDX( astGetFullType( n ), n->subtype, s, ofs, n->idx.mult, vidx )
			end if
		elseif( vp ) then
			vr = irAllocVRPTR( astGetFullType( n ), n->subtype, ofs, vp )
		else
			vr = irAllocVRVAR( astGetFullType( n ), n->subtype, s, ofs )
		end if

		vr->vector = n->vector
	end if

	astDelNode( idx )
	astDelNode( var_ )

	function = vr
end function
