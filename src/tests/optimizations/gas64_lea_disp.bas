'' Peephole-ul gas64 "lea reg, adresa" + "mov disp[reg], x" -> "mov disp+adresa, x"
'' (ir-gas64.bas, check_optim(), OPTIMIZATION 4) lipea cele două deplasări ca text:
'' "8" + "0[r11]" devenea 80[r11], deci câmpul se scria la +80, peste alte date.
'' Se vedea la un constructor inlinat pentru un câmp imbricat (FB.Optional( of T ) cu un T
'' care are constructor, într-un UDT cu constructor implicit). Rezultatul trebuie să fie
'' același pe orice backend, cu și fără inline.

#include once "fbcunit.bi"

SUITE( fbc_tests.optimizations.gas64_lea_disp )

	type Amount
		units as longint
		scale as long
		flag as short
		declare constructor( )
		declare constructor( byval u as longint, byval s as long )
	end type

	constructor Amount( )
		units = 1 : scale = 3 : flag = 4
	end constructor

	constructor Amount( byval u as longint, byval s as long )
		units = u : scale = s : flag = 5
	end constructor

	'' fără constructor explicit: cel implicit conține constructorul inlinat al câmpului
	type Opt
		v as Amount
		has as boolean
	end type

	type Rec
		id as longint
		text as string
		price as Amount
		disc as Opt
	end type

	'' câmpul imbricat la mijloc, cu zone de gardă de o parte și de alta: o deplasare
	'' greșită (80 în loc de 8, 120 în loc de 12) scrie în `after`
	type Guarded
		before( 0 to 3 ) as longint
		o as Opt
		after( 0 to 23 ) as longint
	end type

	dim shared as Rec shrec
	dim shared as Opt sharr( 0 to 2 )

	#macro CHECK_AMOUNT( a, u, s, f )
		CU_ASSERT_EQUAL( (a).units, u )
		CU_ASSERT_EQUAL( (a).scale, s )
		CU_ASSERT_EQUAL( (a).flag, f )
	#endmacro

	sub hReset( byref r as Rec, byval p as Rec ptr )
		r.disc.v.constructor( 11, 12 )
		CHECK_AMOUNT( p->disc.v, 11, 12, 5 )
		p->disc.v.constructor( 21, 22 )
		CHECK_AMOUNT( r.disc.v, 21, 22, 5 )
		r.disc.v = Amount( 31, 32 )
		CHECK_AMOUNT( p->disc.v, 31, 32, 5 )
	end sub

	TEST( localVar )
		dim as Rec r
		CHECK_AMOUNT( r.price, 1, 3, 4 )
		CHECK_AMOUNT( r.disc.v, 1, 3, 4 )
		CU_ASSERT_EQUAL( r.disc.has, FALSE )
		CU_ASSERT_EQUAL( r.id, 0 )
		CU_ASSERT_EQUAL( len( r.text ), 0 )
	END_TEST

	TEST( staticVar )
		static as Rec r
		CHECK_AMOUNT( r.price, 1, 3, 4 )
		CHECK_AMOUNT( r.disc.v, 1, 3, 4 )
	END_TEST

	TEST( sharedVar )
		CHECK_AMOUNT( shrec.price, 1, 3, 4 )
		CHECK_AMOUNT( shrec.disc.v, 1, 3, 4 )
		shrec.disc.v.constructor( 41, 42 )
		CHECK_AMOUNT( shrec.disc.v, 41, 42, 5 )
	END_TEST

	TEST( arrayElement )
		for i as integer = 0 to 2
			CHECK_AMOUNT( sharr(i).v, 1, 3, 4 )
		next
		sharr(1).v.constructor( 51, 52 )
		CHECK_AMOUNT( sharr(0).v, 1, 3, 4 )
		CHECK_AMOUNT( sharr(1).v, 51, 52, 5 )
		CHECK_AMOUNT( sharr(2).v, 1, 3, 4 )
	END_TEST

	TEST( byrefAndPtr )
		dim as Rec r
		hReset( r, @r )
	END_TEST

	TEST( heap )
		dim as Rec ptr p = new Rec
		CHECK_AMOUNT( p->price, 1, 3, 4 )
		CHECK_AMOUNT( p->disc.v, 1, 3, 4 )
		delete p
	END_TEST

	TEST( neighbours )
		dim as Guarded g
		CHECK_AMOUNT( g.o.v, 1, 3, 4 )
		for i as integer = 0 to 3
			CU_ASSERT_EQUAL( g.before(i), 0 )
		next
		for i as integer = 0 to 23
			CU_ASSERT_EQUAL( g.after(i), 0 )
		next
	END_TEST

END_SUITE
