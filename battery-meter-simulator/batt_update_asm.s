.text                           # IMPORTANT: subsequent stuff is executable
.global set_batt_from_ports
        
## ENTRY POINT FOR REQUIRED FUNCTION
set_batt_from_ports:
        /*
                char        short        int        long        
                b           w            l          q           <-- instruction
                ------------------------------------------
                8-bit       16-bit       32-bit     64-bit
                %al         %ax          %eax       %rax        <-- ret val
                %bl         %bx          %ebx       %rbx
                %cl         %cx          %ecx       %rcx        <-- arg 4
                %dl         %dx          %edx       %rdx        <-- arg 3
                %sil        %si          %esi       %rsi        <-- arg 2
                %dil        %di          %edi       %rdi        <-- arg 1
                .           .            .          .
                .           .            .          .
                .           .            .          .
                
                ------------------------------------------

                BATT_VOLTAGE_PORT  -->  16-bit (w)
                BATT_STATUS_PORT   -->   8-bit (b)
                batt->mlvots       -->  16-bit (w)
                batt->percent      -->   8-bit (b)
                batt->mode         -->   8-bit (b)

                ------------------------------------------
                
                when want to divide: (ex: 5 / 10)
                rax / eax / ax  --> numerator
                rbx / ebx / bx  --> denominator

                movq    $5, %rax
                movq    $10, %rbx
                cqto
                idivq   %rbx
        */

        ## assembly instructions here
        ## %rdi is the pointer to (batt_t *)

        ## a useful technique for this problem
        movw    BATT_VOLTAGE_PORT(%rip), %si    # BATT_VOLTAGE_PORT  -->  16-bit (w)
        # load global variable into register
        # Check the C type of the variable
        #    char / short / int / long
        # and use one of
        #    movb / movw / movl / movq 
        # and appropriately sized destination register    

        pushq   %rbx
        # check if battery percent is negative. if so,
        # return 1.
        movw    $0, %cx                 # cx = 0
        cmpw    %cx, %si                # if(BATT_VOLTAGE_PORT > 0)
        jl      .indicate_error         # else (if negative), indicate error (return 1)

                                        # move BATT_VOLTAGE_PORT to appropriate register for division
        movw    %si, %ax                # ax = BATT_VOLTAGE_PORT 
        movw    $2, %bx                 # bx = 2
        # cqto
        # cwtl
        cwtd                            # changed to 'cwtd' after TA help (piazza post @469)
        idivw   %bx                     # ax (batt_vol) = BATT_VOLTAGE_PORT / 2
                                        # batt->mlvolts --> 2 bytes (w)
        movw    %ax, 0(%rdi)            # batt->mlvolts = batt_vol;

        movw    %ax, %dx                # make copy before calc percent
                                        # ax = dx --> dx = batt_vol

        # check if voltage is less than 3.0V. if so,
        # it's unsafe to discharge, and set battery 
        # percentage to 0.
        movw    $3000, %cx
        cmpw    %cx, %dx                # if(batt_vol < 3000)
        jl      .discharge_unsafe       # set battery percent to 0

.continue_1:
        subw    $3000, %ax              # ax = (ax - 3000) --> BATT_VOLTAGE_PORT = (BATT_VOLTAGE_PORT - 3000)
        movw    $8, %bx                 # bx = 8
        # cqto
        # cwtl
        cwtd                            # changed to 'cwtd' after TA help (piazza post @469)
        idivw   %bx                     # ax / bx --> ax = (BATT_VOLTAGE_PORT - 3000) / 8

        # +-----------------------------------------------------+
        # | Note: at this point:                                |
        # |                     dx = BATT_VOLTAGE_PORT/batt_vol |
        # |                     ax = batt_per                   |
        # +-----------------------------------------------------+

        # # check if voltage is less than 3.0V. if so,                         ---+
        # # it's unsafe to discharge, and set battery                             |    
        # # percentage to 0.                                                      | --- moved this check earlier (line 85-89) bcus
        # movw    $3000, %cx                                                      |     battery percent was being overwritten to 0.
        # cmpw    %cx, %dx                # if(batt_vol < 3000)                   |     even though it worked fine in c code.
        # jl      .discharge_unsafe       # set battery percent to 0              |     
        #                                                                         |
# .continue_1:                                                                 ---+
        # check if percent is less than or equal to 0. if so,
        # set percentage to 0 as it cannot be negative, and set field
        # by jumping to appropriate label.
        movw    $0, %cx
        cmpw    %cx, %ax                # if(batt_per <= 0)
        jle     .batt_percent_0         # set battery percent to 0

.continue_2:
        # check if percentage is greater than or equal to 100. if so,
        # set percentage to 100 as it cannot be more than 100, and set field
        # by jumping to appropriate label.
        movw    $100, %cx
        cmpw    %cx, %ax                # else if(batt_per >= 100)
        jge     .batt_percent_100       # set battery percent to 100

.continue_3:
        # check if percentage is between 0-100%. if so,
        # set field. start by checking whether battery percent
        # is greater than 0. if so, jump to appropriate label
        # to check whether battery percent is less than 100. if so,
        # set battery percent, else, return.
        movw    $0, %cx
        cmpw    %cx, %ax                # else if(batt_per > 0 ...
        jg      .check_batt_below_100   #                      ... && batt_per < 100)

.continue_4:
        /*
            Copied from P2:

              0 0 0 0 0 0 0 0  <-- BATT_STATUS_PORT (suppose index 4 is 0.)     --+
            & 0 0 0 1 0 0 0 0  <-- 0b00010000                                     | FIRST 'IF' STATEMENT to check bit value at index 4.
              ---------------                                                     | bit at index 4 is 0, means voltage light is on.
              0 0 0 0 0 0 0 0  <-- 0b00000000 (8-bit) or 0 (int).               --+


              0 0 0 1 0 0 0 0  <-- BATT_STATUS_PORT (suppose index 4 is 1.)     --+
            & 0 0 0 1 0 0 0 0  <-- 0b00010000                                     | SECOND 'IF' STATEMENT to check bit value at index 4. 
              ---------------                                                     | bit at index 4 is 1, means percent light is on.
              0 0 0 1 0 0 0 0  <-- 0b00010000 (8-bit) or 16 (int).              --+
        */
        movb    BATT_STATUS_PORT(%rip), %sil    # move global variable (BATT_STATUS_PORT)
                                                # into sil
        # check if bit at index 4 is 0. if so,
        # set mode to volts (2).
        andb    $0b00010000, %sil               # if((BATT_STATUS_PORT & 0b00010000) ...
        cmpb    $0b00000000, %sil               #                                    ... == 0b00000000)
        je      .mode_vol                       # set batt->mode to volts

.continue_5:
        # check if bit at index 4 is 1. if so,
        # set mode to percent (1).
        andb    $0b00010000, %sil               # if((BATT_STATUS_PORT & 0b00010000) ...
        cmpb    $0b00010000, %sil               #                                    ... == 0b00010000)
        je      .mode_per                       # set batt->mode to percent

.continue_6:
        ## DON'T FORGET TO RETURN FROM FUNCTIONS
        popq    %rbx
        movl    $0, %eax
        ret

# LABELS for jumps
.indicate_error:
        popq    %rbx
        movl    $1, %eax               
        ret                             # return 1

.discharge_unsafe:                      # batt->percent --> 1 bytes (b)
        movb    $0, %al                 # batt_per = 0
        movb    %al, 2(%rdi)            # batt->percent = batt_per      
        # ret                           # return ends func,
        jmp     .continue_1             # jump back up instead.

.batt_percent_0:
        movb    $0, %al                 # batt_per = 0
        movb    %al, 2(%rdi)            # batt->percent = batt_per
        # ret                           # return ends func,
        jmp     .continue_2             # jump back up instead.

.batt_percent_100:
        movb    $100, %al               # batt_per = 100
        movb    %al, 2(%rdi)            # batt->percent = batt_per
        # ret
        jmp     .continue_3

.check_batt_below_100:                  # ... && batt_per < 100)
        movb    $100, %cl
        cmpb    %cl, %al
        jle     .set_batt_percent
        # ret
        jmp     .continue_4

.set_batt_percent:
        movb    %al, 2(%rdi)            # batt->percent = batt_per
        # ret
        jmp     .continue_4

.mode_vol:                              # batt->mode = 1 bytes (b)
        movb    $2, 3(%rdi)             # batt->mode = 2
        # ret
        jmp     .continue_5

.mode_per:
        movb    $1, 3(%rdi)             # batt->mode = 1
        # ret
        jmp     .continue_6
// Uses the two global variables (ports) BATT_VOLTAGE_PORT and
// BATT_STATUS_PORT to set the fields of the parameter 'batt'.  If
// BATT_VOLTAGE_PORT is negative, then battery has been wired wrong;
// no fields of 'batt' are changed and 1 is returned to indicate an
// error.  Otherwise, sets fields of batt based on reading the voltage
// value and converting to percent using the provided formula. Returns
// 0 on a successful execution with no errors. This function DOES NOT
// modify any global variables but may access global variables.
//
// CONSTRAINT: Avoids the use of the division operation as much as
// possible. Makes use of shift operations in place of division where
// possible.
//
// CONSTRAINT: Uses only integer operations. No floating point
// operations are used as the target machine does not have a FPU.

### Change to definint semi-global variables used with the next function 
### via the '.data' directive
.data                           # IMPORTANT: use .data directive for data section
	
my_int:                         # declare location an single int
        .int 1234               # value 1234

other_int:                      # declare another accessible via name 'other_int'
        .int 0b0101             # binary value as per C '0b' convention

my_array:                       # declare multiple ints sequentially starting at location
        .int 20                 # 'my_array' for an array. Each are spaced 4 bytes from the
        .int 0x00014            # next and can be given values using the same prefixes as 
        .int 0b11110            # are understood by gcc.

lights:
        .int 0b0111111    # index  0 = light bit pattern for 0
        .int 0b0000110    # index  1 = light bit pattern for 1
        .int 0b1011011    # index  2 = light bit pattern for 2
        .int 0b1001111    # index  3 = light bit pattern for 3
        .int 0b1100110    # index  4 = light bit pattern for 4
        .int 0b1101101    # index  5 = light bit pattern for 5
        .int 0b1111101    # index  6 = light bit pattern for 6
        .int 0b0000111    # index  7 = light bit pattern for 7
        .int 0b1111111    # index  8 = light bit pattern for 8
        .int 0b1101111    # index  9 = light bit pattern for 9
        .int 0b0000000    # index 10 = light bit pattern for blank
        .int 0b1000000    # index 11 = light bit pattern for negative

## WARNING: Don't forget to switch back to .text as below
## Otherwise you may get weird permission errors when executing 
.text

.global  set_display_from_batt

## ENTRY POINT FOR REQUIRED FUNCTION
set_display_from_batt:
        # push regs on to stack (FILO)
        pushq   %r12                    # push callee save reg onto stack
        pushq   %r13                    # push callee save reg onto stack
        pushq   %r14                    # push callee save reg onto stack
        pushq   %r15                    # push callee save reg onto stack
        pushq   %rbx                    # push callee save reg onto stack

        # ex from overview vid
        # leaq    number_bit_mask_array(%rip), %rax   # %rax = &number_bit_mask_array[0]

        # reset display by setting all bits to 0
        // movl    $0, BATT_DISPLAY_PORT(%rip)             # int reset = 0;
        //                                                 # *display = reset;
        # need to use (%rsi) instead of BATT_DISPLAY_PORT(%rip).
        # since, rsi is second arg and func calls *display as second arg.
        movl    $0, (%rsi)
        
        /*
                when want to divide (from slides and TA help):
                ex: 5 / 10
                    rax / eax / ax  --> numerator
                    rbx / ebx / bx  --> denominator

                    movq    $5, %rax
                    movq    $10, %rbx
                    cqto
                    idivq   %rbx

                    after division: rax = 5 / 10
                                    rdx = 5 % 10
        */
        # volatge is 4 digits and need to extract first 3 digits only (starting from left (thousands place)).
        # extract ones place digit to check for rounding up. if ones place digit is greater than or equal to 5,
        # then add 1 to tens place digit.
        # 
        # ex: 4 7 2 3 v
        #     ^ ^ ^ ^
        #     | | | |
        #     | | | +--- ones place
        #     | | +--- tens place
        #     | +--- hundreds place
        #     +--- thousands place
        #
        # regs used:
        #           rax / eax / cx --> batt.mlvolts (no right-shift required as batt.mlvolts has 0 offset)
        #                      r8d --> ones place
        #                      r9d --> tens place
        #                     r10d --> hundreds place
        #                     r11d --> thousands place

        # movw    0(%rdi), %cx            # cx = batt.mlvolts (2 bytes) (w)     # wrong, since batt is not a pointer.
        # movq    %rdi, %rax                                                    # no right-shift required bcus of 0 offset.
        movw    %di, %cx                # batt.mlvots is first 2 bytes (16-bit) of rdi
        cmpw    $0, %cx                 # check if batt.mlvolts is negative before clearing upper 16-bit
        jl      .load_array             # if so, load array ...
        andl    $0xFFFF, %ecx           # clear upper 16-bit (fixed from slide deck 08 (page 7 of 20))
        # cmpl    $0, %ecx                # check if voltage is neagtive
        # jl      .load_array             # if so, load array before displaying error
        movl    $0, %r8d                # int vol_ones_place = 0
        movl    $0, %r9d                # int vol_tens_place = 0
        movl    $0, %r10d               # int vol_hundreds_place = 0
        movl    $0, %r11d               # int vol_thousands_place = 0

        # calculations for ones place: vol_ones_place = vol_to_display % 10
        # divide batt.mlvots by 10 and move remainder (fourth digit from left)
        # to appropriate reg.
        movl    %ecx, %eax              # eax =  batt.mlvolts --> numerator
        movl    $10, %ebx               # ebx = 10            --> denominator
        # cltq                            # "convert long to quad" sign extend eax to rax
        cqto
        idivl   %ebx                    # eax / ebx --> batt.mlvolts % 10
        movl    %edx, %r8d              # edx contains remainder
                                        # move to appropriate reg for ones place (%r8d)
        # cmpl    $5, %r8d
        # jge     .vol_tens_place_round_up

        # calculations for tens place: vol_tens_place = (vol_to_display / 10) % 10
        # divide batt.mlvots by 10 and divide once again for modulus 10. then,
        # move remainder (third digit from left) to appropriate reg.
        #
        # logic fixed after piazza post @469:
        # after division: rax family stores (/ 10) and rdx family stores (% 10)
        # since, rax family is being used for numerator, just divide again 
        # for (vol_to_display / 10) % 10, and result is stored in rdx family.
                                        # reset ecx/cx value to batt.mlvolts
        # movw    0(%rdi), %cx            # cx = batt.mlvolts (2 bytes) (w)     # wrong, since batt is not a pointer.
        # movq    %rdi, %rax                                                    # no right-shift required bcus of 0 offset.
        movw    %di, %cx                # batt.mlvots is first 2 bytes (16-bit) of rdi
        andl    $0xFFFF, %ecx           # clear upper 16-bit
        movl    %ecx, %eax              # eax =  batt.mlvolts --> numerator
        movl    $10, %ebx               # ebx = 10            --> denominator
        # cltq                            # "convert long to quad" sign extend eax to rax
        cqto
        idivl   %ebx                    # (eax / ebx) --> (batt.mlvolts / 10)
        # movl    %ecx, %eax              # eax =  batt.mlvolts --> numerator           # don't need this as it divides the same numerator again... (piazza post @469)
        movl    $10, %ebx               # ebx = 10            --> denominator
        # cltq                            # "convert long to quad" sign extend eax to rax
        cqto
        idivl   %ebx                    # (eax / ebx) % ebx --> (batt.mlvolts / 10) % 10
        movl    %edx, %r9d              # edx contains remainder
                                        # move to appropriate reg for tens place (%r9d)  

        # calculations for hundreds place: vol_hundreds_place = (vol_to_display / 100) % 10
        # divide batt.mlvots by 100 and divide once again for modulus 10. then,
        # move remainder (second digit from left) to appropriate reg.
        #
        # logic fixed after piazza post @469:
        # after division: rax family stores (/ 10) and rdx family stores (% 10)
        # since, rax family is being used for numerator, just divide again 
        # for (vol_to_display / 100) % 10, and result is stored in rdx family.
                                        # reset ecx/cx value to batt.mlvolts
        # movw    0(%rdi), %cx            # cx = batt.mlvolts (2 bytes) (w)     # wrong, since batt is not a pointer.
        # movq    %rdi, %rax                                                    # no right-shift required bcus of 0 offset.
        movw    %di, %cx                # batt.mlvots is first 2 bytes (16-bit) of rdi
        andl    $0xFFFF, %ecx           # clear upper 16-bit
        movl    %ecx, %eax              # eax =  batt.mlvolts --> numerator
        movl    $100, %ebx              # ebx = 100           --> denominator
        # cltq                            # "convert long to quad" sign extend eax to rax
        cqto
        idivl   %ebx                    # (eax / ebx) --> (batt.mlvolts / 100)
        # movl    %ecx, %eax              # eax =  batt.mlvolts --> numerator           # don't need this as it divides the same numerator again... (piazza post @469)
        movl    $10, %ebx               # ebx = 10            --> denominator
        # cltq                            # "convert long to quad" sign extend eax to rax
        cqto
        idivl   %ebx                    # (eax / ebx) % ebx --> (batt.mlvolts / 100) % 10
        movl    %edx, %r10d             # edx contains remainder
                                        # move to appropriate reg for tens place (%r10d)

        # check if ones place digit is greater than
        # or equal to 5. if so, round up by adding 1.
        # also check if tens place digit is greater than
        # or equal to 9, if so, carry over one to hundreds
        # place. 
        cmpl    $5, %r8d
        jge     .vol_tens_place_round_up   

.continue_7:
        # calculations for thousands place: vol_thousands_place = (vol_to_display / 1000) % 10
        # divide batt.mlvots by 1000 and divide once again for modulus 10. then,
        # move remainder (left-most digit) to appropriate reg.
        #
        # logic fixed after piazza post @469:
        # after division: rax family stores (/ 10) and rdx family stores (% 10)
        # since, rax family is being used for numerator, just divide again for  
        # (vol_to_display / 10000) % 10, and result is stored in rdx family.
                                          # reset ecx/cx value to batt.mlvolts
        # movw    0(%rdi), %cx            # cx = batt.mlvolts (2 bytes) (w)     # wrong, since batt is not a pointer.
        # movq    %rdi, %rax                                                    # no right-shift required bcus of 0 offset.
        movw    %di, %cx                # batt.mlvots is first 2 bytes (16-bit) of rdi
        andl    $0xFFFF, %ecx           # clear upper 16-bit
        movl    %ecx, %eax              # eax =  batt.mlvolts --> numerator
        movl    $1000, %ebx             # ebx = 1000          --> denominator
        # cltq                            # "convert long to quad" sign extend eax to rax
        cqto
        idivl   %ebx                    # (eax / ebx) --> (batt.mlvolts / 100)
        # movl    %ecx, %eax              # eax =  batt.mlvolts --> numerator           # don't need this as it divides the same numerator again... (piazza post @469)
        movl    $10, %ebx               # ebx = 10            --> denominator
        # cltq                            # "convert long to quad" sign extend eax to rax
        cqto
        idivl   %ebx                    # (eax / ebx) % ebx --> (batt.mlvolts / 100) % 10
        movl    %edx, %r11d             # edx contains remainder
                                        # move to appropriate reg for tens place (%r11d)

        # +----------------------------------------------------------+
        # | Note: at this point:                                     |
        # |                     rax / ecx / cx = batt.mlvotls        |
        # |                                r8d = vol ones place      |
        # |                                r9d = vol tens place      |
        # |                               r10d = vol hundreds place  |
        # |                               r11d = vol thousands place |
        # +----------------------------------------------------------+

        # extract each digit from battery percentage one-by-one starting from right-most (ones place).
        # right-most digit can simply be extracted by modulus (%) 10. then, check if battery is double digit by
        # checking if it's greater than 9, as only then, will we have a middle digit (tens place). if so, divide (/)
        # battery percentage by 10, and then modulus (%) 10 to extract middle digit. then, check if battery has a left-most
        # digit (hundreds place), by checking if battery percentage is greater than 99. if so, set left-most digit as 1,
        # bcus battery percentage cannot be more than 100%.
        #
        # ex: 1 0 0 %
        #     ^ ^ ^
        #     | | |
        #     | | +--- ones place
        #     | +--- tens place
        #     +--- hundreds place
        #
        # regs used:
        #            rax --> batt.percent (shift rax right by 16 to access batt.percent)
        #           r12d --> ones place
        #           r13d --> tens place
        #           r14d --> hundreds place

        # pushq   %rbx                    # push callee save reg onto stack
        # pushq   %r12                    # push callee save reg onto stack
        # pushq   %r13                    # push callee save reg onto stack
        # pushq   %r14                    # push callee save reg onto stack
        # pushq   %r15                    # push callee save reg onto stack

        # movb    2(%rdi), %sil           # dl =  batt.percent (1 bytes) (b)    # wrong, since batt is not a pointer.
        movq    %rdi, %rax                                                      # use right-shift instead bcus of packed struct.
        shrq    $16, %rax                                                       # 16 in this case, bcus batt.percent.
        andq    $0xFF, %rax             # added bcus percent was being calculated wrong (clears upper 8-bit).
                                        # fixed from slide deck 08 (page 7 of 20) and lab06.
        movl    $0, %r12d               # int per_ones_place = 0

        # movl    $0, %r13d                     # int per_tens_place = 0 <-- initialize only if battery is double digit
        cmpq    $9, %rax                                        # check if battery is double digit
        jg      .batt_is_double_digit                           # if so, initialize tens place
        jmp     .skip_ones_tens_place_initialization            # else, skip tens and hundreds place initialization
        
.batt_is_double_digit:                  # initialize tens place
        movl    $0, %r13d               # int per_tens_place = 0

        # movl    $0, %r14d                     # int per_tens_place = 0 <-- initialize only if battery is tripple digit
        cmpq    $99, %rax                                       # check if battery is tripple digit
        jg      .batt_is_tripple_digit                          # if so, initialize hundreds place
        jmp     .skip_ones_tens_place_initialization            # else, skip hundreds place initialization

.batt_is_tripple_digit:                 # initialize hundreds place
        movl    $0, %r14d               # int per_hundreds_place = 0

.skip_ones_tens_place_initialization:
        # calculations for ones place: per_ones_place = per_to_display % 10
        # divide batt.percent by 10 and move remainder (third digit from left)
        # to appropriate reg.
        # movl    %esi, %eax                     # eax = batt.percent --> numerator    # no need for this, since batt.percent is already in rax / eax
        movl    $10, %ebx                       # ebx = 10           --> denominator
        # cltq                                  # "convert long to quad" sign extend eax to rax
        cqto
        idivl   %ebx                            # eax / ebx --> batt.percent % 10
        movl    %edx, %r12d                     # edx contains remainder
                                                # move to appropriate reg for ones place (%r12d)

        # check if battery is double digit. if so,
        # extract middle digit
        # cmpb    $9, 2(%rdi)                    # if(per_to_display > 9)       # wrong, since batt is not a pointer.
        movq    %rdi, %rax                                                      # use right-shift instead bcus of packed struct.
        shrq    $16, %rax                                                       # 16 in this case, bcus batt.percent.
        andq    $0xFF, %rax                     # added bcus percent was being calculated wrong (clears upper 8-bit).
                                                # fixed from slide deck 08 (page 7 of 20) and lab06.
        cmpq    $9, %rax                        # if(per_to_display > 9)
        jg      .per_calc_tens_place
        
.continue_8:
        # check if battery is tripple digit. if so,
        # set left-most digit as 1, bcus max percent = 100.
        # cmpb    $99, 2(%rdi)                    # if(per_to_display > 99)     # wrong, since batt is not a pointer.
        movq    %rdi, %rax                                                      # use right-shift instead bcus of packed struct.
        shrq    $16, %rax                                                       # 16 in this case, bcus batt.percent.
        andq    $0xFF, %rax                     # added bcus percent was being calculated wrong (clears upper 8-bit).
                                                # fixed from slide deck 08 (page 7 of 20) and lab06.
        cmpq    $99, %rax                       # if(per_to_display > 99)
        jg      .per_calc_hundreds_place        # set hundreds place to 1, bcus max percent = 100.

        # +----------------------------------------------------------+
        # | Note: at this point:                                     |
        # |                     rsi / esi / si = batt.percent        |
        # |                               r12d = per ones place      |
        # |                               r13d = per tens place      |
        # |                               r14d = per hundreds place  |
        # +----------------------------------------------------------+

.continue_9:
.load_array:
        /*
                from slides:
                        Arrays
                        Usually: base + index × size
                        arr[i] = 12;
                        movl $12,(%rdi,%rsi,4)

                        int x = arr[j];
                        movl (%rdi,%rcx,4),%r8d

                        movl (%rsi, %rcx, 4), %rax      # rax = rsi[rcx]
        */
        # load array in to reg
        # ex from overview vid: leaq number_bit_mask_array(%rip), %rax
        # leaq    lights(%rip), %rax              # load array into rax
        leaq    lights(%rip), %rbx
                                                # can reuse rbx since all values for vol and per
                                                # ones, tens, hundreds, thousands place were moved
                                                # to r8d, r9d, r10d, r11d, r12d, r13d, r14d.

        # ex from slides: movl (%rsi, %rcx, 4), %rax # rax = rsi[rcx]
        # movl    (%rax, %rdx, 4), %eax           # eax = lights[rdx]
        # +------------------------+
        # | Note:                  |
        # |      eax = lights[rdx] |
        # +------------------------+

        # had to add this towards the end as i didn't account
        # for error logic. need to check for negative twice
        # bcus eax / cx have been changed by this check...
        #
        # ... check for negative again after loading array
        # before jump to display_error
        movw    %di, %cx                # batt.mlvots is first 2 bytes (16-bit) of rdi
        cmpw    $0, %cx                 # check if voltage is neagtive
        jl      .display_error          # if so, display error

        # check if mode is voltage. if so, turn on voltage 'v' and decimal point '.' light. then,
        # search lights[] array to find appropriate bit patterns for digits at tens, hundreds,
        # and thousands place (ignore ones place). then, bit shift those bit patterns at correct
        # indexes of *display. tens place digit starting at index 3, hundreds place digit starting
        # at index 10, and thousands place digit starting at index 17.
        # 
        # to display proper battery level (inside battery), add if-statements to check which range battery falls under.
        # |
        # +--> logic: first, start by checking whether the battery percent is single, double or tripple digit. once known,
        #             then check which range battery falls under. to do this, use seperate if-statements. for ex: if
        #             battery is double digit, check which double digit range it falls under.. 29, 49, 69, 89, or 99.
        #             whichever range batter falls under, display battery level upto that range. if batter is single digit (< 10),
        #             only display level if greater than or equal to 5, else, do not display battery level.
        #
        # reg used for display: r15d
        # 
        # note: need to shift all bits at once together as doing it one-by-one resets all other bits!!
        movq    %rdi, %rax
        shrq    $24, %rax
        andq    $0xFF, %rax                     # added bcus percent was being calculated wrong (clears upper 8-bit).
                                                # fixed from slide deck 08 (page 7 of 20) and lab06.
        cmpq    $2, %rax
        # cmpb    $2, 3(%rdi)                     # if(batt.mode != mode_vol) --> mode_vol = 2
        jne     .check_mod_per                  # jump to check if mode is percent
                                                # and skip vol display
        movq    %rdi, %rax
        shrq    $16, %rax
        andq    $0xFF, %rax                             # added bcus percent was being calculated wrong (clears upper 8-bit).
                                                        # fixed from slide deck 08 (page 7 of 20) and lab06.

        ## if(per_to_display > 99){    // check if battery is tripple digit
        #    *display = (1 << 1) | (1 << 2) |    // turn on voltage 'v' and decimal '.' light
        #               (lights[vol_tens_place] << 3) | (lights[vol_hundreds_place] << 10) | (lights[vol_thousands_place] << 17) |
        #               (1 << 24) | (1 << 25) | (1 << 26) | (1 << 27) | (1 << 28);   // display battery level according to range
        #  }
        #
        ## if(per_to_display > 99){     // check if battery is tripple digit
                # cmpl    $99, 2(%rdi)                           # doesn't work bcus batt.mlvolts is packed struct...
                movq    %rdi, %rax
                shrq    $16, %rax
                andq    $0xFF, %rax                             # added bcus percent was being calculated wrong (clears upper 8-bit).
                                                                # fixed from slide deck 08 (page 7 of 20) and lab06.
                cmpq    $99, %rax
                jle     .is_batt_double_digit_vol
                # *display = (1 << 1) |
                movl    $1, %r15d
                shll    $1, %r15d                               
                # orl     %r15d, BATT_DISPLAY_PORT(%rip)        # this doesn't work. use (%rsi) instead.   
                orl     %r15d, (%rsi)                           # turn on voltage 'v' light
                # (1 << 2) |
                movl    $1, %r15d
                shll    $2, %r15d           
                # orl     %r15d, BATT_DISPLAY_PORT(%rip)          
                orl     %r15d, (%rsi)                           # turn on decimal '.' light
                # (lights[vol_tens_place] << 3) |
                movl    (%rbx, %r9, 4), %r15d                   # move vol_tens_place (r9d) bits from lights[] array into r15d
                shll    $3, %r15d                               # shift left vol_tens_place by 3 to appropriate display bit               
                # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                orl     %r15d, (%rsi)
                # (lights[vol_hundreds_place] << 10) |
                movl    (%rbx, %r10, 4), %r15d                  # move vol_hundreds_place (r10d) bits from lights[] array into r15d
                shll    $10, %r15d                              # shift left vol_hundreds_place by 10 to appropriate display bit               
                # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                orl     %r15d, (%rsi)
                # (lights[vol_thousands_place] << 17) |
                movl    (%rbx, %r11, 4), %r15d                  # move vol_thousands_place (r11d) bits from lights[] array into r15d
                shll    $17, %r15d                              # shift left vol_thousands_place by 17 to appropriate display bit               
                # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                orl     %r15d, (%rsi)
                # display full battery level by setting bits
                # 24-28 to 1.
                # (1 << 24) |
                movl    $1, %r15d
                shll    $24, %r15d
                # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                orl     %r15d, (%rsi)
                # (1 << 25) |
                movl    $1, %r15d
                shll    $25, %r15d
                # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                orl     %r15d, (%rsi)
                # (1 << 26) |
                movl    $1, %r15d
                shll    $26, %r15d
                # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                orl     %r15d, (%rsi)
                # (1 << 27) |
                movl    $1, %r15d
                shll    $27, %r15d
                # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                orl     %r15d, (%rsi)
                # (1 << 28)
                movl    $1, %r15d
                shll    $28, %r15d
                # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                orl     %r15d, (%rsi)
                jmp     .return
        #  }

.is_batt_double_digit_vol:
        ## else if(per_to_display > 9) {        // check if battery range is double digit
        # cmpl    $9, 2(%rdi)
        movq    %rdi, %rax
        shrq    $16, %rax
        andq    $0xFF, %rax                     # added bcus percent was being calculated wrong (clears upper 8-bit).
                                                # fixed from slide deck 08 (page 7 of 20) and lab06.
        cmpq    $9, %rax
        jle     .is_batt_single_digit_vol

                ## if(per_to_display <= 29){   // check which double digit battery range does battery falls under
                #      *display = (1 << 1) | (1 << 2) |    // turn on voltage 'v' and decimal '.' light 
                #                 (lights[vol_tens_place] << 3) | (lights[vol_hundreds_place] << 10) | (lights[vol_thousands_place] << 17) |   // display voltage
                #                 (1 << 24);   // display battery level according to range
                #  }
                #
                ## if(per_to_display <= 29){
                        # *display = (1 << 1) |
                        # cmpl    $29, 2(%rdi)           # doesn't work bcus batt.mlvolts is packed struct...
                        movq    %rdi, %rax
                        shrq    $16, %rax
                        andq    $0xFF, %rax             # added bcus percent was being calculated wrong (clears upper 8-bit).
                                                        # fixed from slide deck 08 (page 7 of 20) and lab06.
                        cmpq    $29, %rax
                        jg      .check_per_49_vol
                        # *display = (1 << 1) |
                        movl    $1, %r15d
                        shll    $1, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)         # turn on voltage 'v' light
                        orl     %r15d, (%rsi)
                        # (1 << 2) |
                        movl    $1, %r15d
                        shll    $2, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)         # turn on decimal '.' light
                        orl     %r15d, (%rsi)
                        # (lights[vol_tens_place] << 3) |
                        movl    (%rbx, %r9, 4), %r15d                   # move vol_tens_place (r9d) bits from lights[] array into r15d
                        shll    $3, %r15d                               # shift left vol_tens_place by 3 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[vol_hundreds_place] << 10) |
                        movl    (%rbx, %r10, 4), %r15d                  # move vol_hundreds_place (r10d) bits from lights[] array into r15d
                        shll    $10, %r15d                              # shift left vol_hundreds_place by 10 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[vol_thousands_place] << 17) |
                        movl    (%rbx, %r11, 4), %r15d                  # move vol_thousands_place (r11d) bits from lights[] array into r15d
                        shll    $17, %r15d                              # shift left vol_thousands_place by 17 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 24)
                        movl    $1, %r15d
                        shll    $24, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)   
                        jmp     .return        
                ## }
.check_per_49_vol:
                ## else if(per_to_display <= 49){  // check battery range
                #           *display = (1 << 1) | (1 << 2) |    // turn on voltage 'v' and decimal '.' light
                #                      (lights[vol_tens_place] << 3) | (lights[vol_hundreds_place] << 10) | (lights[vol_thousands_place] << 17) |   // display voltage
                #                      (1 << 24) | (1 << 25);   // display battery level according to range
                # }
                #
                ## else if(per_to_display <= 49){
                        # cmpl    $49, 2(%rdi)           # doesn't work bcus batt.mlvolts is packed struct...
                        movq    %rdi, %rax
                        shrq    $16, %rax
                        andq    $0xFF, %rax             # added bcus percent was being calculated wrong (clears upper 8-bit).
                                                        # fixed from slide deck 08 (page 7 of 20) and lab06.
                        cmpq    $49, %rax
                        jg      .check_per_69_vol
                        # *display = (1 << 1) |
                        movl    $1, %r15d
                        shll    $1, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)         # turn on voltage 'v' light
                        orl     %r15d, (%rsi)
                        # (1 << 2) |
                        movl    $1, %r15d
                        shll    $2, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)         # turn on decimal '.' light
                        orl     %r15d, (%rsi)
                        # (lights[vol_tens_place] << 3) |
                        movl    (%rbx, %r9, 4), %r15d                   # move vol_tens_place (r9d) bits from lights[] array into r15d
                        shll    $3, %r15d                               # shift left vol_tens_place by 3 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[vol_hundreds_place] << 10) |
                        movl    (%rbx, %r10, 4), %r15d                  # move vol_hundreds_place (r10d) bits from lights[] array into r15d
                        shll    $10, %r15d                              # shift left vol_hundreds_place by 10 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[vol_thousands_place] << 17) |
                        movl    (%rbx, %r11, 4), %r15d                  # move vol_thousands_place (r11d) bits from lights[] array into r15d
                        shll    $17, %r15d                              # shift left vol_thousands_place by 17 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 24) |
                        movl    $1, %r15d
                        shll    $24, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 25) 
                        movl    $1, %r15d
                        shll    $25, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        jmp     .return
                #  }
.check_per_69_vol:
                ## else if(per_to_display <= 69){  // check battery range
                #          *display = (1 << 1) | (1 << 2) |    // turn on voltage 'v' and decimal '.' light 
                #                     (lights[vol_tens_place] << 3) | (lights[vol_hundreds_place] << 10) | (lights[vol_thousands_place] << 17) |   // display voltage
                #                     (1 << 24) | (1 << 25) | (1 << 26);   // display battery level according to range
                #  }
                #
                ## else if(per_to_display <= 69){
                        # cmpl    $69, 2(%rdi)           # doesn't work bcus batt.mlvolts is packed struct...
                        movq    %rdi, %rax
                        shrq    $16, %rax
                        andq    $0xFF, %rax             # added bcus percent was being calculated wrong (clears upper 8-bit).
                                                        # fixed from slide deck 08 (page 7 of 20) and lab06.
                        cmpq    $69, %rax
                        jg      .check_per_89_vol
                        # *display = (1 << 1) |
                        movl    $1, %r15d
                        shll    $1, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)         # turn on voltage 'v' light
                        orl     %r15d, (%rsi)
                        # (1 << 2) |
                        movl    $1, %r15d
                        shll    $2, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)         # turn on decimal '.' light
                        orl     %r15d, (%rsi)
                        # (lights[vol_tens_place] << 3) |
                        movl    (%rbx, %r9, 4), %r15d                   # move vol_tens_place (r9d) bits from lights[] array into r15d
                        shll    $3, %r15d                               # shift left vol_tens_place by 3 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[vol_hundreds_place] << 10) |
                        movl    (%rbx, %r10, 4), %r15d                  # move vol_hundreds_place (r10d) bits from lights[] array into r15d
                        shll    $10, %r15d                              # shift left vol_hundreds_place by 10 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[vol_thousands_place] << 17) |
                        movl    (%rbx, %r11, 4), %r15d                  # move vol_thousands_place (r11d) bits from lights[] array into r15d
                        shll    $17, %r15d                              # shift left vol_thousands_place by 17 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 24) |
                        movl    $1, %r15d
                        shll    $24, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 25) |
                        movl    $1, %r15d
                        shll    $25, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 26)
                        movl    $1, %r15d
                        shll    $26, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi) 
                        jmp     .return 
                #  }
.check_per_89_vol:
                ## else if(per_to_display <= 89){  // check battery range
                #           *display = (1 << 1) | (1 << 2) |    // turn on voltage 'v' and decimal '.' light 
                #                      (lights[vol_tens_place] << 3) | (lights[vol_hundreds_place] << 10) | (lights[vol_thousands_place] << 17) |   // display voltage
                #                      (1 << 24) | (1 << 25) | (1 << 26) | (1 << 27);   // display battery level according to range
                #  }
                #
                ## else if(per_to_display <= 89){
                        # cmpl    $89, 2(%rdi)           # doesn't work bcus batt.mlvolts is packed struct...
                        movq    %rdi, %rax
                        shrq    $16, %rax
                        andq    $0xFF, %rax             # added bcus percent was being calculated wrong (clears upper 8-bit).
                                                        # fixed from slide deck 08 (page 7 of 20) and lab06.
                        cmpq    $89, %rax
                        jg      .check_per_99_vol
                        # *display = (1 << 1) |
                        movl    $1, %r15d
                        shll    $1, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)          # turn on voltage 'v' light
                        orl     %r15d, (%rsi)
                        # (1 << 2) |
                        movl    $1, %r15d
                        shll    $2, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)          # turn on decimal '.' light
                        orl     %r15d, (%rsi)
                        # (lights[vol_tens_place] << 3) |
                        movl    (%rbx, %r9, 4), %r15d                   # move vol_tens_place (r9d) bits from lights[] array into r15d
                        shll    $3, %r15d                               # shift left vol_tens_place by 3 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[vol_hundreds_place] << 10) |
                        movl    (%rbx, %r10, 4), %r15d                  # move vol_hundreds_place (r10d) bits from lights[] array into r15d
                        shll    $10, %r15d                              # shift left vol_hundreds_place by 10 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[vol_thousands_place] << 17) |
                        movl    (%rbx, %r11, 4), %r15d                  # move vol_thousands_place (r11d) bits from lights[] array into r15d
                        shll    $17, %r15d                              # shift left vol_thousands_place by 17 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 24) |
                        movl    $1, %r15d
                        shll    $24, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 25) |
                        movl    $1, %r15d
                        shll    $25, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 26) |
                        movl    $1, %r15d
                        shll    $26, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 27)
                        movl    $1, %r15d
                        shll    $27, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        jmp     .return
                #  }
.check_per_99_vol:
                ## else if(per_to_display <= 99){  // check battery range
                #           *display = (1 << 1) | (1 << 2) |    // turn on voltage 'v' and decimal '.' light 
                #                      (lights[vol_tens_place] << 3) | (lights[vol_hundreds_place] << 10) | (lights[vol_thousands_place] << 17) |   // display voltage
                #                      (1 << 24) | (1 << 25) | (1 << 26) | (1 << 27) | (1 << 28);   // display battery level according to range
                #  }
                #
                ## else if(per_to_display <= 99){
                        # *display = (1 << 1) |
                        movl    $1, %r15d
                        shll    $1, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)         # turn on voltage 'v' light
                        orl     %r15d, (%rsi)
                        # (1 << 2) |
                        movl    $1, %r15d
                        shll    $2, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)          # turn on decimal '.' light
                        orl     %r15d, (%rsi)
                        # (lights[vol_tens_place] << 3) |
                        movl    (%rbx, %r9, 4), %r15d                   # move vol_tens_place (r9d) bits from lights[] array into r15d
                        shll    $3, %r15d                               # shift left vol_tens_place by 3 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[vol_hundreds_place] << 10) |
                        movl    (%rbx, %r10, 4), %r15d                  # move vol_hundreds_place (r10d) bits from lights[] array into r15d
                        shll    $10, %r15d                              # shift left vol_hundreds_place by 10 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[vol_thousands_place] << 17) |
                        movl    (%rbx, %r11, 4), %r15d                  # move vol_thousands_place (r11d) bits from lights[] array into r15d
                        shll    $17, %r15d                              # shift left vol_thousands_place by 17 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 24) |
                        movl    $1, %r15d
                        shll    $24, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 25) |
                        movl    $1, %r15d
                        shll    $25, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 26) |
                        movl    $1, %r15d
                        shll    $26, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 27) |
                        movl    $1, %r15d
                        shll    $27, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 28)
                        movl    $1, %r15d
                        shll    $28, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        jmp     .return
                #  }
        #  }

.is_batt_single_digit_vol:
        ## else if(per_to_display < 10){   // check if battery is single digit
                ## if(per_to_display >= 5){    // check if battery is within range to display level
                #      *display = (1 << 1) | (1 << 2) |    // turn on voltage 'v' and decimal '.' light 
                #             (lights[vol_tens_place] << 3) | (lights[vol_hundreds_place] << 10) | (lights[vol_thousands_place] << 17) |   // display voltage
                #             (1 << 24);   // display battery level according to range
                #  }
                #
                ## if(per_to_display >= 5){
                        # cmpl    $5, 2(%rdi)            # doesn't work bcus batt.mlvolts is packed struct...
                        movq    %rdi, %rax
                        shrq    $16, %rax
                        andq    $0xFF, %rax             # added bcus percent was being calculated wrong (clears upper 8-bit).
                                                        # fixed from slide deck 08 (page 7 of 20) and lab06.
                        cmpq    $5, %rax
                        jl      .no_batt_level_vol
                        # *display = (1 << 1) |
                        movl    $1, %r15d
                        shll    $1, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)          # turn on voltage 'v' light
                        orl     %r15d, (%rsi)
                        # (1 << 2) |
                        movl    $1, %r15d
                        shll    $2, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)          # turn on decimal '.' light
                        orl     %r15d, (%rsi)
                        # (lights[vol_tens_place] << 3) |
                        movl    (%rbx, %r9, 4), %r15d                   # move vol_tens_place (r9d) bits from lights[] array into r15d
                        shll    $3, %r15d                               # shift left vol_tens_place by 3 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[vol_hundreds_place] << 10) |
                        movl    (%rbx, %r10, 4), %r15d                  # move vol_hundreds_place (r10d) bits from lights[] array into r15d
                        shll    $10, %r15d                              # shift left vol_hundreds_place by 10 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[vol_thousands_place] << 17) |
                        movl    (%rbx, %r11, 4), %r15d                  # move vol_thousands_place (r11d) bits from lights[] array into r15d
                        shll    $17, %r15d                              # shift left vol_thousands_place by 17 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 24)
                        movl    $1, %r15d
                        shll    $24, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        jmp     .return
                #  } 
.no_batt_level_vol:
                ## else{        // else, don't display battery level
                #       *display = (1 << 1) | (1 << 2) |    // turn on voltage 'v' and decimal '.' light 
                #                  (lights[vol_tens_place] << 3) | (lights[vol_hundreds_place] << 10) | (lights[vol_thousands_place] << 17);    // display voltage
                #  }
                #
                ## else {
                        # *display = (1 << 1) |
                        movl    $1, %r15d
                        shll    $1, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)          # turn on voltage 'v' light
                        orl     %r15d, (%rsi)
                        # (1 << 2) |
                        movl    $1, %r15d
                        shll    $2, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)          # turn on decimal '.' light
                        orl     %r15d, (%rsi)
                        # (lights[vol_tens_place] << 3) |
                        movl    (%rbx, %r9, 4), %r15d                   # move vol_tens_place (r9d) bits from lights[] array into r15d
                        shll    $3, %r15d                               # shift left vol_tens_place by 3 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[vol_hundreds_place] << 10) |
                        movl    (%rbx, %r10, 4), %r15d                  # move vol_hundreds_place (r10d) bits from lights[] array into r15d
                        shll    $10, %r15d                              # shift left vol_hundreds_place by 10 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[vol_thousands_place] << 17) |
                        movl    (%rbx, %r11, 4), %r15d                  # move vol_thousands_place (r11d) bits from lights[] array into r15d
                        shll    $17, %r15d                              # shift left vol_thousands_place by 17 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        jmp     .return
                #  }
        #  }

.check_mod_per: 
        /*
                check if mode is percent. if so, check whether battery is single digit (< 10), double digit (> 9), 
                or tripple digit (> 99), as need to display appropriate number of digits and leave empty digit space
                blank (blank is stored in lights[] array at index 10).

                to display proper battery level (inside battery), add if-statements to check which range battery falls under.
                |
                +--> logic: first, start by checking whether the battery percent is single, double or tripple digit. once known,
                        then check which range battery falls under. to do this, use seperate if-statements. for ex:
                        if batter is double digit, check which double digit range it falls under.. 29, 49, 69, 89, or 99.
                        whichever range batter falls under, display battery level upto that range. if batter is single digit (< 10),
                        only display level if greater than or equal to 5, else, do not display battery level.


                note: need to shift all bits at once together as doing it one-by-one resets all other bits!!
        */
        # cmpb    $1, 3(%rdi)             # if(batt.mode != mode_per) --> mode_per = 1  # doesn't work bcus batt.mode is packed struct...
        movq    %rdi, %rax
        shrq    $24, %rax
        andq    $0xFF, %rax             # added bcus percent was being calculated wrong (clears upper 8-bit).
                                        # fixed from slide deck 08 (page 7 of 20) and lab06.
        cmpq    $1, %rax                # check if mode is percent. if not,
        jne     .display_error          # jump to display error if mode is not 1 or 2.

        # new case: check if battery is 0%. if so,
        # set ones, tens, hundreds place to 0 and 
        # battery level bits to 0.
        movq    %rdi, %rax
        shrq    $16, %rax
        andq    $0xFF, %rax             # added bcus percent was being calculated wrong (clears upper 8-bit).
                                        # fixed from slide deck 08 (page 7 of 20) and lab06.
        cmpq    $0, %rax
        je      .battery_level_0_per

        ## if(per_to_display > 99){    // check if battery is tripple digit
        #      *display = (1 << 0) |   // turn on percent '%' light
        #                 (lights[per_ones_place] << 3) | (lights[per_tens_place] << 10) | (lights[per_hundreds_place] << 17) |    // display percent
        #                 (1 << 24) | (1 << 25) | (1 << 26) | (1 << 27) | (1 << 28);   // display battery level according to range
        #  }
        #
        ## if(per_to_display > 99){
                # cmpl    $99, 2(%rdi)           # doesn't work bcus batt.percent is packed struct...
                movq    %rdi, %rax
                shrq    $16, %rax
                andq    $0xFF, %rax             # added bcus percent was being calculated  (clears upper 8-bit).
                                                # fixed from slide deck 08 (page 7 of 20) and lab06.
                cmpq    $99, %rax
                jle     .is_batt_double_digit_per
                # *display = (1 << 0) |
                movl    $1, %r15d
                shll    $0, %r15d           
                # orl     %r15d, BATT_DISPLAY_PORT(%rip)          # turn on percent '%' light   # doesn't work.. use (%rsi) instead
                orl     %r15d, (%rsi)
                # (lights[per_ones_place] << 3) |
                movl    (%rbx, %r12, 4), %r15d                  # move per_ones_place (r12d) bits from lights[] array into r15d
                shll    $3, %r15d                               # shift left per_ones_place by 3 to appropriate display bit               
                # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                orl     %r15d, (%rsi)
                # (lights[per_tens_place] << 10) |
                movl    (%rbx, %r13, 4), %r15d                  # move per_tens_place (r13d) bits from lights[] array into r15d
                shll    $10, %r15d                              # shift left per_tens_place by 10 to appropriate display bit               
                # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                orl     %r15d, (%rsi)
                # (lights[per_hundreds_place] << 17) |
                movl    (%rbx, %r14, 4), %r15d                  # move per_hundreds_place (r14d) bits from lights[] array into r15d
                shll    $17, %r15d                              # shift left per_hundreds_place by 17 to appropriate display bit               
                # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                orl     %r15d, (%rsi)
                # (1 << 24) |
                movl    $1, %r15d
                shll    $24, %r15d
                # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                orl     %r15d, (%rsi)
                # (1 << 25) |
                movl    $1, %r15d
                shll    $25, %r15d
                # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                orl     %r15d, (%rsi)
                # (1 << 26) |
                movl    $1, %r15d
                shll    $26, %r15d
                # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                orl     %r15d, (%rsi)
                # (1 << 27) |
                movl    $1, %r15d
                shll    $27, %r15d
                # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                orl     %r15d, (%rsi)
                # (1 << 28)
                movl    $1, %r15d
                shll    $28, %r15d
                # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                orl     %r15d, (%rsi)
                jmp     .return
        #  }

.is_batt_double_digit_per:
        ## else if(per_to_display > 9) {        // check if battery range is double digit
        # cmpl    $9, 2(%rdi)            # doesn't work bcus batt.percent is packed struct...
        movq    %rdi, %rax
        shrq    $16, %rax
        andq    $0xFF, %rax             # added bcus percent was being calculated wrong (clears upper 8-bit).
                                        # fixed from slide deck 08 (page 7 of 20) and lab06.
        cmpq    $9, %rax
        jle     .is_batt_single_digit_per

                ## if(per_to_display <= 29){   // check battery range
                #      *display = (1 << 0) |   // turn on percent '%' light 
                #                 (lights[per_ones_place] << 3) | (lights[per_tens_place] << 10) | (lights[blank] << 17) | // display percent
                #                 (1 << 24);   // display battery level according to range
                #  }
                #
                ## if(per_to_display <= 29){
                        # cmpl    $29, 2(%rdi)           # doesn't work bcus batt.percent is packed struct...
                        movq    %rdi, %rax
                        shrq    $16, %rax
                        andq    $0xFF, %rax             # added bcus percent was being calculated wrong (clears upper 8-bit).
                                                        # fixed from slide deck 08 (page 7 of 20) and lab06.
                        cmpq    $29, %rax
                        jg      .check_per_49_per
                        # *display = (1 << 0) |
                        movl    $1, %r15d
                        shll    $0, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)          # turn on percent '%' light
                        orl     %r15d, (%rsi)
                        # (lights[per_ones_place] << 3) |
                        movl    (%rbx, %r12, 4), %r15d                  # move per_ones_place (r12d) bits from lights[] array into r15d
                        shll    $3, %r15d                               # shift left per_ones_place by 3 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[per_tens_place] << 10) |
                        movl    (%rbx, %r13, 4), %r15d                  # move per_tens_place (r13d) bits from lights[] array into r15d
                        shll    $10, %r15d                              # shift left per_tens_place by 10 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[blank] << 17) |
                        movq    $10, %r14                               # "blank" at index 10
                        movl    (%rbx, %r14, 4), %r15d                  # move 'blank' (index = 10) bits from lights[] array into r15d
                        shll    $17, %r15d                              # shift left per_hundreds_place by 17 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 24)
                        movl    $1, %r15d
                        shll    $24, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi) 
                        jmp     .return          
                ## }
.check_per_49_per:
                ## else if(per_to_display <= 49){  // check battery range
                #           *display = (1 << 0) |   // turn on percent '%' light
                #                      (lights[per_ones_place] << 3) | (lights[per_tens_place] << 10) | (lights[blank] << 17) |   // display voltage
                #                      (1 << 24) | (1 << 25);   // display battery level according to range
                # }
                #
                ## else if(per_to_display <= 49){
                        # cmpl    $49, 2(%rdi)           # doesn't work bcus batt.percent is packed struct...
                        movq    %rdi, %rax
                        shrq    $16, %rax
                        andq    $0xFF, %rax             # added bcus percent was being calculated wrong (clears upper 8-bit).
                                                        # fixed from slide deck 08 (page 7 of 20) and lab06.
                        cmpq    $49, %rax
                        jg      .check_per_69_per
                        # *display = (1 << 0) |
                        movl    $1, %r15d
                        shll    $0, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)          # turn on percent '%' light
                        orl     %r15d, (%rsi)
                        # (lights[per_ones_place] << 3) |
                        movl    (%rbx, %r12, 4), %r15d                  # move per_ones_place (r12d) bits from lights[] array into r15d
                        shll    $3, %r15d                               # shift left per_ones_place by 3 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[per_tens_place] << 10) |
                        movl    (%rbx, %r13, 4), %r15d                  # move per_tens_place (r13d) bits from lights[] array into r15d
                        shll    $10, %r15d                              # shift left per_tens_place by 10 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[blank] << 17) |
                        movq    $10, %r14                               # "blank" at index 10
                        movl    (%rbx, %r14, 4), %r15d                  # move 'blank' (index = 10) bits from lights[] array into r15d
                        shll    $17, %r15d                              # shift left per_hundreds_place by 17 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 24)
                        movl    $1, %r15d
                        shll    $24, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi) 
                        # (1 << 25) 
                        movl    $1, %r15d
                        shll    $25, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        jmp     .return
                #  }
.check_per_69_per:
                ## else if(per_to_display <= 69){  // check battery range
                #          *display = (1 << 0) |   // turn on percent '%' light 
                #                     (lights[per_ones_place] << 3) | (lights[per_tens_place] << 10) | (lights[blank] << 17) |   // display voltage
                #                     (1 << 24) | (1 << 25) | (1 << 26);   // display battery level according to range
                #  }
                #
                ## else if(per_to_display <= 69){
                        # cmpl    $69, 2(%rdi)           # doesn't work bcus batt.percent is packed struct...
                        movq    %rdi, %rax
                        shrq    $16, %rax
                        andq    $0xFF, %rax             # added bcus percent was being calculated wrong (clears upper 8-bit).
                                                        # fixed from slide deck 08 (page 7 of 20) and lab06.
                        cmpq    $69, %rax
                        jg      .check_per_89_per
                        # *display = (1 << 0) |
                        movl    $1, %r15d
                        shll    $0, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)          # turn on percent '%' light
                        orl     %r15d, (%rsi)
                        # (lights[per_ones_place] << 3) |
                        movl    (%rbx, %r12, 4), %r15d                  # move per_ones_place (r12d) bits from lights[] array into r15d
                        shll    $3, %r15d                               # shift left per_ones_place by 3 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[per_tens_place] << 10) |
                        movl    (%rbx, %r13, 4), %r15d                  # move per_tens_place (r13d) bits from lights[] array into r15d
                        shll    $10, %r15d                              # shift left per_tens_place by 10 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[blank] << 17) |
                        movq    $10, %r14                               # "blank" at index 10
                        movl    (%rbx, %r14, 4), %r15d                  # move 'blank' (index = 10) bits from lights[] array into r15d
                        shll    $17, %r15d                              # shift left per_hundreds_place by 17 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 24)
                        movl    $1, %r15d
                        shll    $24, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi) 
                        # (1 << 25) 
                        movl    $1, %r15d
                        shll    $25, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 26)
                        movl    $1, %r15d
                        shll    $26, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        jmp     .return  
                #  }
.check_per_89_per:
                ## else if(per_to_display <= 89){  // check battery range
                #           *display = (1 << 0) |   // turn on percent '%' light 
                #                      (lights[per_ones_place] << 3) | (lights[per_tens_place] << 10) | (lights[blank] << 17) |   // display voltage
                #                      (1 << 24) | (1 << 25) | (1 << 26) | (1 << 27);   // display battery level according to range
                #  }
                #
                ## else if(per_to_display <= 89){
                        # cmpl    $89, 2(%rdi)           # doesn't work bcus batt.percent is packed struct...
                        movq    %rdi, %rax
                        shrq    $16, %rax
                        andq    $0xFF, %rax             # added bcus percent was being calculated wrong (clears upper 8-bit).
                                                        # fixed from slide deck 08 (page 7 of 20) and lab06.
                        cmpq    $89, %rax
                        jg      .check_per_99_per
                        # *display = (1 << 0) |
                        movl    $1, %r15d
                        shll    $0, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)          # turn on percent '%' light
                        orl     %r15d, (%rsi)
                        # (lights[per_ones_place] << 3) |
                        movl    (%rbx, %r12, 4), %r15d                  # move per_ones_place (r12d) bits from lights[] array into r15d
                        shll    $3, %r15d                               # shift left per_ones_place by 3 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[per_tens_place] << 10) |
                        movl    (%rbx, %r13, 4), %r15d                  # move per_tens_place (r13d) bits from lights[] array into r15d
                        shll    $10, %r15d                              # shift left per_tens_place by 10 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[blank] << 17) |
                        movq    $10, %r14                               # "blank" at index 10
                        movl    (%rbx, %r14, 4), %r15d                  # move 'blank' (index = 10) bits from lights[] array into r15d
                        shll    $17, %r15d                              # shift left per_hundreds_place by 17 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 24)
                        movl    $1, %r15d
                        shll    $24, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi) 
                        # (1 << 25) 
                        movl    $1, %r15d
                        shll    $25, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 26)
                        movl    $1, %r15d
                        shll    $26, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi) 
                        # (1 << 27)
                        movl    $1, %r15d
                        shll    $27, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        jmp     .return
                #  }
.check_per_99_per:
                ## else if(per_to_display <= 99){  // check battery range
                #           *display = (1 << 0) |   // turn on percent '%' light 
                #                      (lights[per_ones_place] << 3) | (lights[per_tens_place] << 10) | (lights[blank] << 17) |   // display voltage
                #                      (1 << 24) | (1 << 25) | (1 << 26) | (1 << 27) | (1 << 28);   // display battery level according to range
                #  }
                #
                ## else if(per_to_display <= 99){
                        # *display = (1 << 0) |
                        movl    $1, %r15d
                        shll    $0, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)          # turn on percent '%' light
                        orl     %r15d, (%rsi)
                        # (lights[per_ones_place] << 3) |
                        movl    (%rbx, %r12, 4), %r15d                  # move vol_ones_place (r9d) bits from lights[] array into r15d
                        shll    $3, %r15d                               # shift left vol_ones_place by 3 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[per_tens_place] << 10) |
                        movl    (%rbx, %r13, 4), %r15d                  # move vol_tens_place (r10d) bits from lights[] array into r15d
                        shll    $10, %r15d                              # shift left vol_tens_place by 10 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[blank] << 17) |
                        movq    $10, %r14                               # "blank" at index 10
                        movl    (%rbx, %r14, 4), %r15d                  # move 'blank' (index = 10) bits from lights[] array into r15d
                        shll    $17, %r15d                              # shift left vol_hundreds_place by 17 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 24) |
                        movl    $1, %r15d
                        shll    $24, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 25) |
                        movl    $1, %r15d
                        shll    $25, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 26) |
                        movl    $1, %r15d
                        shll    $26, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 27) |
                        movl    $1, %r15d
                        shll    $27, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 28)
                        movl    $1, %r15d
                        shll    $28, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        jmp     .return
                #  }
        #  }

.is_batt_single_digit_per:
        ## else if(per_to_display < 10){   // check if battery is single digit
                ## if(per_to_display >= 5){    // check if battery is within range to display level
                #      *display = (1 << 0) |   // turn on percent '%' light 
                #                 (lights[per_ones_place] << 3) | (lights[blank] << 10) | (lights[blank] << 17) |   // display voltage
                #                 (1 << 24);   // display battery level according to range
                #  }
                #
                ## if(per_to_display >= 5){
                        # *display = (1 << 0) |
                        # cmpl    $5, 2(%rdi)            # doesn't work bcus batt.percent is packed struct...
                        movq    %rdi, %rax
                        shrq    $16, %rax
                        andq    $0xFF, %rax             # added bcus percent was being calculated wrong (clears upper 8-bit).
                                                        # fixed from slide deck 08 (page 7 of 20) and lab06.
                        cmpq    $5, %rax
                        jl      .no_batt_level_per
                        # *display = (1 << 1) |
                        movl    $1, %r15d
                        shll    $0, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)          # turn on percent '%' light
                        orl     %r15d, (%rsi)
                        # (lights[per_ones_place] << 3) |
                        movl    (%rbx, %r12, 4), %r15d                  # move vol_ones_place (r9d) bits from lights[] array into r15d
                        shll    $3, %r15d                               # shift left vol_ones_place by 3 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[blank] << 10) |
                        movl    $10, %r13d                              # "blank" at index 10
                        movl    (%rbx, %r13, 4), %r15d                  # move 'blank' (index = 10) bits from lights[] array into r15d
                        shll    $10, %r15d                              # shift left vol_tens_place by 10 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[blank] << 17) |
                        movl    $10, %r14d                              # "blank" at index 10
                        movl    (%rbx, %r14, 4), %r15d                  # move 'blank' (index = 10) bits from lights[] array into r15d
                        shll    $17, %r15d                              # shift left vol_hundreds_place by 17 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (1 << 24)
                        movl    $1, %r15d
                        shll    $24, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        jmp     .return
                #  }
.no_batt_level_per:
                ## else{        // else, don't display battery level
                #       *display = (1 << 0) |   // turn on percent '%' light 
                #                  (lights[vol_tens_place] << 3) | (lights[vol_hundreds_place] << 10) | (lights[vol_thousands_place] << 17);    // display voltage
                #  }
                #
                ## else {
                        # *display = (1 << 0) |
                        movl    $1, %r15d
                        shll    $0, %r15d           
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)        # turn on percent '%' light
                        orl     %r15d, (%rsi)
                        # (lights[per_ones_place] << 3) |
                        movl    (%rbx, %r12, 4), %r15d                  # move per_ones_place (r12d) bits from lights[] array into r15d
                        shll    $3, %r15d                               # shift left per_ones_place by 3 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[per_tens_place] << 10) |
                        movl    $10, %r13d                              # move 'blank' (index = 10) to tens place
                        movl    (%rbx, %r13, 4), %r15d                  # move per_tens_place (r13d) bits from lights[] array into r15d
                        shll    $10, %r15d                              # shift left per_tens_place by 10 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (lights[per_hundreds_place] << 17) |
                        movl    $10, %r14d                              # move 'blank' (index = 10) to hundreds place
                        movl    (%rbx, %r14, 4), %r15d                  # move per_hundreds_place (r14d) bits from lights[] array into r15d
                        shll    $17, %r15d                              # shift left per_hundreds_place by 17 to appropriate display bit               
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # set all battery level display bits to 0.
                        # (0 << 24) |
                        movl    $0, %r15d
                        shll    $24, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (0 << 25) |
                        movl    $0, %r15d
                        shll    $25, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (0 << 26) |
                        movl    $0, %r15d
                        shll    $26, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (0 << 27) |
                        movl    $0, %r15d
                        shll    $27, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        # (0 << 28)
                        movl    $0, %r15d
                        shll    $28, %r15d                              # display battery level according to range
                        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
                        orl     %r15d, (%rsi)
                        jmp     .return
                #  }
        #  }
        
.return:
        ## DON'T FORGET TO RETURN FROM FUNCTIONS
        # pop regs in LIFO
        popq    %rbx            # pop callee save reg off of stack
        popq    %r15            # pop callee save reg off of stack
        popq    %r14            # pop callee save reg off of stack
        popq    %r13            # pop callee save reg off of stack
        popq    %r12            # pop callee save reg off of stack
        movl    $0, %eax        # return 0
        ret

# LABELS for jumps
.display_error:        
        # need to use (%rsi) instead of BATT_DISPLAY_PORT(%rip).
        # since, rsi is second arg and func calls *display as second arg.
        movl    $0, (%rsi)              # int reset = 0;
                                        # *display = reset;
        # set all 31-bit to 1.
        # *display = (1 << 0) |
        movl    $1, %r15d
        shll    $0, %r15d
        orl     %r15d, (%rsi)  
        # (1 << 1) |
        movl    $1, %r15d
        shll    $1, %r15d
        orl     %r15d, (%rsi) 
        # (1 << 2) |
        movl    $1, %r15d
        shll    $2, %r15d
        orl     %r15d, (%rsi) 
        # set ones place to 8
        movl    $8, %r9d
        movl    (%rbx, %r9, 4), %r15d
        shll    $3, %r15d
        orl     %r15d, (%rsi)
        # set tens place to 8
        movl    $8, %r10d
        movl    (%rbx, %r10, 4), %r15d
        shll    $10, %r15d
        orl     %r15d, (%rsi)
        # set hundreds place to 8
        movl    $8, %r11d
        movl    (%rbx, %r11, 4), %r15d
        shll    $17, %r15d 
        orl     %r15d, (%rsi)
        # set all display bits to 1.
        # (1 << 24) |
        movl    $1, %r15d
        shll    $24, %r15d                              
        orl     %r15d, (%rsi)
        # (1 << 25) |
        movl    $1, %r15d
        shll    $25, %r15d                              
        orl     %r15d, (%rsi)
        # (1 << 26) |
        movl    $1, %r15d
        shll    $26, %r15d                              
        orl     %r15d, (%rsi)
        # (1 << 27) |
        movl    $1, %r15d
        shll    $27, %r15d                              
        orl     %r15d, (%rsi)
        # (1 << 28)
        movl    $1, %r15d
        shll    $28, %r15d                              
        orl     %r15d, (%rsi)
        # (1 << 29)
        movl    $1, %r15d
        shll    $29, %r15d                              
        orl     %r15d, (%rsi)
        # (1 << 30)
        movl    $1, %r15d
        shll    $30, %r15d                              
        orl     %r15d, (%rsi)
        # (1 << 31)
        movl    $1, %r15d
        shll    $31, %r15d                              
        orl     %r15d, (%rsi)
        # pop regs in LIFO (before return)
        popq    %rbx            # pop callee save reg off of stack
        popq    %r15            # pop callee save reg off of stack
        popq    %r14            # pop callee save reg off of stack
        popq    %r13            # pop callee save reg off of stack
        popq    %r12            # pop callee save reg off of stack
        movl    $1, %eax        # return 1
        ret

.vol_tens_place_round_up:                       # round up tens place
        cmpl    $9, %r9d                        # before rounding up tens place,
                                                # check if tens place is greater than
                                                # or equal to 9. if so, set tens place
        # added for testnum=26 call-4
        jge     .carry_one_hundreds_place       # to 0, and carry over one to hundreds place.
        addl    $1, %r9d                        # by adding 1
        jmp     .continue_7                     # else, jump to hundreds place calculation

.carry_one_hundreds_place:
        movl    $0, %r9d                        # set tens place to 0
        addl    $1, %r10d                       # add 1 to hundreds place
        jmp     .continue_7                     # jump to hundreds place calculation

.per_calc_tens_place:
        # calculations for tens place: per_tens_place = (per_to_display / 10) % 10
        # divide batt.percent by 10 and divide once again for modulus 10. then,
        # move remainder (second digit from left) to appropriate reg.
        #
        # logic fixed after piazza post @469:
        # after division: rax family stores (/ 10) and rdx family stores (% 10)
        # since, rax family is being used for numerator, just divide again for  
        # (vol_to_display / 10000) % 10, and result is stored in rdx family.
                                          # reset esi/sil value to batt.percent
        # movb    2(%rdi), %sil           # dl =  batt.percent (1 bytes) (b)
        movq    %rdi, %rax              # access batt.percent (via packed struct)
        shrq    $16, %rax               # right-shift 16 bits to access
        andq    $0xFF, %rax             # added bcus percent was being calculated wrong (clears upper 8-bit).
                                        # fixed from slide deck 08 (page 7 of 20) and lab06.

        # movl    %esi, %eax              # eax =  batt.percent --> numerator
        movl    $10, %ebx               # ebx = 10            --> denominator
        # cltq                            # "convert long to quad" sign extend eax to rax       # doesn't work...
        cqto
        idivl   %ebx                    # (eax / ebx) --> (batt.percent / 10)
        # movl    %ecx, %eax              # eax =  batt.percent --> numerator           # don't need this as it divides the same numerator again... (piazza post @469)
        movl    $10, %ebx               # ebx = 10            --> denominator
        # cltq                            # "convert long to quad" sign extend eax to rax       # doesn't work...
        cqto
        idivl   %ebx                    # (eax / ebx) % ebx --> (batt.percent / 10) % 10
        movl    %edx, %r13d             # edx contains remainder
                                        # move to appropriate reg for tens place (%r13d)
        jmp     .continue_8             # jump back to hundreds place calculation

.per_calc_hundreds_place:
        movl    $1, %r14d               # set left-most digit as 1, bcus max percent = 100.
        jmp     .continue_9             # jump back up

.battery_level_0_per:
        # *display = (1 << 0) |
        movl    $1, %r15d
        shll    $0, %r15d           
        # orl     %r15d, BATT_DISPLAY_PORT(%rip)        # turn on percent '%' light
        orl     %r15d, (%rsi)
        # (lights[vol_tens_place] << 3) |
        movl    $0, %r12d
        movl    (%rbx, %r12, 4), %r15d                  # move vol_tens_place (r9d) bits from lights[] array into edi
        shll    $3, %r15d                               # shift left vol_ones_place by 3 to appropriate display bit               
        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
        orl     %r15d, (%rsi)
        # (lights[vol_hundreds_place] << 10) |
         movl    $10, %r13d
        movl    (%rbx, %r13, 4), %r15d                  # move vol_hundreds_place (r10d) bits from lights[] array into edi
        shll    $10, %r15d                              # shift left vol_hundreds_place by 10 to appropriate display bit               
        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
        orl     %r15d, (%rsi)
        # (lights[vol_thousands_place] << 17) |
        movl    $10, %r14d
        movl    (%rbx, %r14, 4), %r15d                  # move vol_thousands_place (r10d) bits from lights[] array into edi
        shll    $17, %r15d                              # shift left vol_thousands_place by 17 to appropriate display bit               
        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
        orl     %r15d, (%rsi)
        # set all display bits to 0.
        # (0 << 24) |
        movl    $0, %r15d
        shll    $24, %r15d                              # display battery level according to range
        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
        orl     %r15d, (%rsi)
        # (0 << 25) |
        movl    $0, %r15d
        shll    $25, %r15d                              # display battery level according to range
        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
        orl     %r15d, (%rsi)
        # (0 << 26) |
        movl    $0, %r15d
        shll    $26, %r15d                              # display battery level according to range
        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
        orl     %r15d, (%rsi)
        # (0 << 27) |
        movl    $0, %r15d
        shll    $27, %r15d                              # display battery level according to range
        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
        orl     %r15d, (%rsi)
        # (0 << 28)
        movl    $0, %r15d
        shll    $28, %r15d                              # display battery level according to range
        # orl     %r15d, BATT_DISPLAY_PORT(%rip)
        orl     %r15d, (%rsi)
        jmp     .return
// Alters the bits of integer pointed to by 'display' to reflect the
// data in struct param 'batt'.  Does not assume any specific bit
// pattern stored at 'display' and completely resets all bits in it on
// successfully completing.  Selects either to show Percent (mode=1) or
// Volts (mode=2). If Volts are displayed, only displays 3 digits
// rounding the lowest digit up or down appropriate to the last digit.
// Calculates each digit to display changes bits at 'display' to show
// the volts/percent according to the pattern for each digit. Modifies
// additional bits to show a decimal place for volts and a 'V' or '%'
// indicator appropriate to the mode. In both modes, places bars in
// the level display as indicated by percentage cutoffs in provided
// diagrams. This function DOES NOT modify any global variables but
// may access global variables.
//
// ERRORS: Early in the function checks that the `mlvolts` field is
// positive and the `mode` field is either 1 or 2. If not, immediately
// returns 1 without changing the `display` parameter. (This error
// checking is new and was not presnet in the Project 2 version)

.global batt_update
        
## ENTRY POINT FOR REQUIRED FUNCTION
batt_update:
	## assembly instructions here
        subq    $40, %rsp                       # reserve stack space for %rsp (copied size from lab07)
        
        ## if(set_batt_from_ports(&batt) != 0){
        #      return 1;   // indicate error
        #  }
        #
        # movl    (%edi), %edi
        # leaq    (%rdi), %rdi                   # move address of batt (%rdi) into first arg reg (rdi)
        leaq    (%rsp), %rdi                    # move &batt address into arg 1 (rdi) (fixed from lab07)
        call    set_batt_from_ports             # call func
        cmpl    $0, %eax                        # check func return value in return reg eax
        jne     .return_1                       # return 1 to indicate error

        ## if(set_display_from_batt(batt, &BATT_DISPLAY_PORT) != 0){
        #      return 1;   // indicate error
        #  }
        #
        movq    (%rsp), %rdi                    # move &batt address into arg 1 (rdi) (fixed from lab07)
        # movl    (%esi), %esi
        leaq    BATT_DISPLAY_PORT(%rip), %rsi   # move &BATT_DISPLAY_PORT address into arg 2 (rsi) (fixed from lab07)
        call    set_display_from_batt
        cmpl    $0, %eax
        jne     .return_1

        ## DON'T FORGET TO RETURN FROM FUNCTIONS
        addq    $40, %rsp                       # clear reserved stack space (copied size from lab07)
        movl    $0, %eax
        ret

.return_1:                                      
        addq    $40, %rsp                       # clear reserved stack space (copied size from lab07)
        movl    $1, %eax                        # return 1 to indicate failure
        ret
// Called to update the battery meter display.  Makes use of
// set_batt_from_ports() and set_display_from_batt() to access battery
// voltage sensor then set the display. Checks these functions and if
// they indicate an error, does NOT change the display.  If functions
// succeed, modifies BATT_DISPLAY_PORT to show current battery level.
// 
// CONSTRAINT: Does not allocate any heap memory as malloc() is NOT
// available on the target microcontroller.  Uses stack and global
// memory only.