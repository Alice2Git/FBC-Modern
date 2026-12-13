#include "fbcunit.bi"

'' String work on several threads at once, each thread on its own data.
''
'' With -mt the temp string descriptors (results of MID, LEFT, &, UCASE, a
'' function returning a STRING, a ZSTRING passed as a STRING...) used to come
'' from one global pool guarded by one global lock, so every string operation
'' of every thread went through that lock. The pools are now per thread (TLS,
'' no lock). This test runs many threads doing all kinds of temp-producing
'' string and ustring operations in parallel, checks every result byte by byte
'' (by indexing, without calling the string runtime again), and repeats the
'' whole run with fresh threads, so per-thread pools are created and freed
'' many times. A pool that leaked a descriptor would run dry after 256 and
'' MID & co. would start returning "" -- the checks would see that too.

#ifndef __FB_DOS__

SUITE( fbc_tests.threads.string_temps_mt )

	const NUM_THREADS = 12
	const NUM_ITER    = 3000
	const NUM_RUNS    = 8

	type WorkItem
		as integer id
		as integer errors
		as integer firstErrLine
		as longint checksum
	end type

	#macro CHECK_( cond )
		if( (cond) = 0 ) then
			if( w->errors = 0 ) then w->firstErrLine = __LINE__
			w->errors += 1
		end if
	#endmacro

	'' a STRING-returning function: its result is a temp descriptor
	function Decorate( byval s as string, byval n as integer ) as string
		return "<" & s & ":" & n & ">"
	end function

	function UDecorate( byref s as const ustring ) as ustring
		return "[" & s & "]"
	end function

	sub Worker( byval p as any ptr )
		dim as WorkItem ptr w = p
		dim as string base_ = "abcdefghijklmnopqrstuvwxyz0123456789-thread-" & w->id & "-"
		dim as integer baseLen = len( base_ )
		dim as string t, u, acc
		dim as zstring * 32 z = "Zstring-" & w->id
		dim as string * 10 f = "fixed"
		dim as ustring us = "ustring-" & w->id, ut
		dim as longint sum = 0

		for i as integer = 1 to NUM_ITER
			dim as integer k = (i mod (baseLen - 8)) + 1

			'' MID: temp result, then assigned (descriptor handed over)
			t = mid( base_, k, 8 )
			CHECK_( len( t ) = 8 )
			for j as integer = 0 to 7
				CHECK_( t[j] = base_[k - 1 + j] )
			next

			'' LEFT / RIGHT / concatenation of temps
			u = left( base_, 3 ) & right( base_, 2 ) & t
			CHECK_( len( u ) = 13 )
			CHECK_( u[0] = base_[0] andalso u[2] = base_[2] )
			CHECK_( u[3] = base_[baseLen - 2] andalso u[4] = base_[baseLen - 1] )
			CHECK_( u[5] = t[0] andalso u[12] = t[7] )

			'' nested temps: UCASE( LCASE( ... ) & ... ), TRIM
			u = ucase( lcase( t ) & "  " )
			CHECK_( len( u ) = 10 )
			if( t[0] >= asc( "a" ) andalso t[0] <= asc( "z" ) ) then
				CHECK_( u[0] = t[0] - 32 )
			end if
			u = trim( "  " & t & "   " )
			CHECK_( len( u ) = 8 andalso u[0] = t[0] andalso u[7] = t[7] )
			u = ltrim( "~~" & t, "~" ) & rtrim( t & "^^", "^" )
			CHECK_( len( u ) = 16 andalso u[8] = t[0] )

			'' search functions on temps
			CHECK_( instr( base_ & "", t ) = k )
			CHECK_( instrrev( "#" & t & "#", "#" ) = 10 )

			'' a function result (temp) inside an expression, and STR()
			u = Decorate( t, i )
			CHECK_( u[0] = asc( "<" ) andalso u[1] = t[0] andalso u[9] = asc( ":" ) )
			CHECK_( valint( mid( u, 11, len( u ) - 11 ) ) = i )

			'' ZSTRING and fixed-length STRING arguments get temp descriptors
			u = z & f
			CHECK_( len( u ) >= len( z ) + 5 andalso u[0] = asc( "Z" ) )
			CHECK_( u[len( z )] = asc( "f" ) )

			'' comparisons with temps on both sides
			CHECK_( mid( base_, k, 3 ) = left( t, 3 ) )
			CHECK_( (left( t, 1 ) < left( t, 1 ) & "a") <> 0 )

			'' self-modification: LEFT on itself, MID statement
			acc = t & t
			acc = left( acc, 12 )
			mid( acc, 1, 2 ) = "##"
			CHECK_( len( acc ) = 12 andalso acc[0] = asc( "#" ) andalso acc[2] = t[2] )

			'' ustring temps (their own per-thread pool)
			ut = UDecorate( us & "/" & i )
			CHECK_( len( ut ) = len( us ) + len( str( i ) ) + 3 )
			CHECK_( left( ut, 1 ) = "[" andalso right( ut, 1 ) = "]" )
			ut = ucase( mid( ut, 2, 7 ) )
			CHECK_( ut = "USTRING" )

			sum += t[0] + len( u ) + len( ut )
		next

		w->checksum = sum
	end sub

	'' the same work, done on the calling thread, gives the expected checksum
	function ExpectedChecksum( byval id as integer ) as longint
		dim as WorkItem w
		w.id = id
		Worker( @w )
		return iif( w.errors = 0, w.checksum, -1 )
	end function

	TEST( parallel_temps )
		dim as WorkItem items(0 to NUM_THREADS - 1)
		dim as any ptr h(0 to NUM_THREADS - 1)
		dim as longint expected(0 to NUM_THREADS - 1)

		for i as integer = 0 to NUM_THREADS - 1
			expected(i) = ExpectedChecksum( i )
			CU_ASSERT( expected(i) > 0 )
		next

		for r as integer = 1 to NUM_RUNS
			for i as integer = 0 to NUM_THREADS - 1
				items(i).id = i
				items(i).errors = 0
				items(i).firstErrLine = 0
				items(i).checksum = 0
				h(i) = threadcreate( @Worker, @items(i) )
				CU_ASSERT( h(i) <> 0 )
			next
			for i as integer = 0 to NUM_THREADS - 1
				threadwait( h(i) )
			next
			for i as integer = 0 to NUM_THREADS - 1
				if( items(i).errors <> 0 ) then
					CU_FAIL( "run " & r & ", thread " & i & ": " & items(i).errors & _
					         " errors, first at line " & items(i).firstErrLine )
				end if
				CU_ASSERT_EQUAL( items(i).checksum, expected(i) )
			next
		next

		'' the main thread's own pools still work after all that
		dim as string m = mid( "main-thread", 6, 6 )
		CU_ASSERT_EQUAL( m, "thread" )
	END_TEST

END_SUITE

#endif
