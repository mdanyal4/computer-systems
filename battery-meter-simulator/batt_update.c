#include "batt.h"
#include <stdio.h>

int set_batt_from_ports(batt_t *batt){
    /*
        voltage field can be set directly as there is no range. however,
        percent range needs to be calculated as if battery is less than or equal 
        to 0, then it is 0%, and if battery is greater than 100, then it is 100%.
    */
    short batt_vol_port = BATT_VOLTAGE_PORT;
    if(batt_vol_port < 0){
        return 1;   // indicate error
    } else{
        short batt_vol = batt_vol_port / 2; // convert reading to voltage
        batt->mlvolts = batt_vol;   // set field
        char batt_per = (batt_vol - 3000) / 8;  // convert voltage to percentage

        if(batt_vol < 3000){            // check if voltage is less than 3.0V
            batt_per = 0;               // if so, it's unsafe to discharge. 
            batt->percent = batt_per;   // set battery percentage to 0.
        }
    
        if(batt_per <= 0){                          // check if percent is less than or equal to 0.
            batt_per = 0;                           // if so, set percentage to 0 as it cannot be negative.
            batt->percent = batt_per;               // set field.
        }
        else if(batt_per >= 100){                   // check if percentage is greater than or equal to 100.
            batt_per = 100;                         // if so, set percentage to 100 as it cannot be more than 100.
            batt->percent = batt_per;               // set field.
        }
        else if(batt_per > 0 && batt_per < 100){    // check if percentage is between 0-100%.
            batt->percent = batt_per;               // if so, set field.
        }

        /*
              0 0 0 0 0 0 0 0  <-- BATT_STATUS_PORT (suppose index 4 is 0.)     --+
            & 0 0 0 1 0 0 0 0  <-- 0b00010000                                     | FIRST 'IF' STATEMENT to check bit value at index 4.
              ---------------                                                     | bit at index 4 is 0, means voltage light is on.
              0 0 0 0 0 0 0 0  <-- 0b00000000 (8-bit) or 0 (int).               --+


              0 0 0 1 0 0 0 0  <-- BATT_STATUS_PORT (suppose index 4 is 1.)     --+
            & 0 0 0 1 0 0 0 0  <-- 0b00010000                                     | SECOND 'IF' STATEMENT to check bit value at index 4. 
              ---------------                                                     | bit at index 4 is 1, means percent light is on.
              0 0 0 1 0 0 0 0  <-- 0b00010000 (8-bit) or 16 (int).              --+
        */
        if((BATT_STATUS_PORT & 0b00010000) == 0b00000000){  // check if bit at index 4 is 0
            batt->mode = 2;                                 // if so, set mode to volts (2).
        } 
        if((BATT_STATUS_PORT & 0b00010000) == 0b00010000){  // check if bit at index 4 is 1
            batt->mode = 1;                                 // if so, set mode to percent (1).
        }
        return 0;
    }
}
// Uses the two global variables (ports) BATT_VOLTAGE_PORT and
// BATT_STATUS_PORT to set the fields of the parameter 'batt'.  If
// BATT_VOLTAGE_PORT is negative, then battery has been wired wrong;
// no fields of 'batt' are changed and 1 is returned to indicate an
// error.  Otherwise, sets fields of batt based on reading the voltage
// value and converting to precent using the provided formula. Returns
// 0 on a successful execution with no errors. This function DOES NOT
// modify any global variables but may access global variables.
//
// BattV = BattVoltPort / 2
// Batt% = (BattV - 3000) / 8
//
// CONSTRAINT: Avoids the use of the division operation as much as
// possible. Makes use of shift operations in place of division where
// possible.
//
// CONSTRAINT: Uses only integer operations. No floating point
// operations are used as the target machine does not have a FPU.
// 
// CONSTRAINT: Limit the complexity of code as much as possible. Do
// not use deeply nested conditional structures. Seek to make the code
// as short, and simple as possible. Code longer than 40 lines may be
// penalized for complexity.

int set_display_from_batt(batt_t batt, int *display){
    /*                                               
          0 = 0b0111111                             ---------------     ---------------     ---------------     -------
          1 = 0b0000110     *display = 24-bits -->  |0|0|0|0|0|0|0|     |0|0|0|0|0|0|0|     |0|0|0|0|0|0|0|     |0|0|0|
          2 = 0b1011011     (excluding 5-bits for   ---------------     ---------------     ---------------     -------
          3 = 0b1001111      battery)                   _______             _______             _______
          4 = 0b1100110                                |       |           |       |           |       |           v
          5 = 0b1101101                                |       |           |       |           |       | 
          6 = 0b1111101                                 _______             _______             _______
          7 = 0b0000111                                |       |           |       |           |       |           %
          8 = 0b1111111                                |       |           |       |           |       |
          9 = 0b1101111                                 _______      .      _______             _______
        " " = 0b0000000  <-- blank
        "-" = 0b1000000  <-- negative
        
               +--^^^--+
        25 |0| |_______| 90-100%    ----+
        26 |0| |_______|  70-89%        |
        27 |0| |_______|  50-69%        | --- battery always shown in percent regardless of mode.
        28 |0| |_______|  30-49%        |
        29 |0| |_______|   5-29%    ----+
            |
            +------------------- set appropriate bit (to 1) to indicate battery level.
                                 ex: battery level = 89%
                                     set bits 26, 27, 28, and 29 to 1.
        ________________________________________________________________________________________________________________

        notes from lab05 (overview vid):
            index:    7 6 5 4 3 2 1 0
            num:   0b 1 1 0 1 1 0 1 0

            set bit: 0 -> 1 (always)
            ------------------------
            ex: set bit at index 2 to 1 
                
                format: (1 << index) | num
                 where: index = 2
                        num = 0b11011010

            set bit: 1 -> 0 (always)
            ------------------------
            ex: set bit at index 3 to 0

                format: ~(1 << index) & num
                 where: index = 3
                        num = 0b11011010
    */

    int reset = 0;
    *display = reset;   // reset display by setting all bits to 0 (no display).

    /*
        create a lights[] array that stores bit patterns for different numbers and signs. 
        store bit pattern for a specific number at the same index in the array. for example, 
        bit pattern to display light for number 4 is stored at index 4 in "lights" array.

        check whether mode is voltage or percent. if mode is voltage, extract first three digits and
        display with decimal point after first digit (2dp). to display each digit, just put the
        specific digit into "HERE" in lights[HERE], so it finds it's appropriate bit pattern, and then
        bit shift to proper index (ex: 4,8,16).

        to extract digits, use modulo (%). any number mod 10 gives it's right most digit. to get the next one (from right),
        simple divie by 100, then mod 10. and then to get the one after that (from right), divide number by 100, then mod 10,
        and so on...

        pasted from doc:
        - Create an array of bit masks for each of the digits 0-9. The 0th element of the array contains a bit mask like 0b0111111 
        which represents the bits that should be set for a 0 digit, the 1th element of this array has a mask like 0b0000011 which 
        are the bits to be set for a 1. There should be ten entries in this array in indices 0-9.
        - Use modulo to determine the integer value for right, middle, and left digits for the display from volts or percent. 
        Each digit should have a value from 0-9 and be Stored in its own variable.
        - Start with an integer variable of 0 (all 0 bits).
        - Use left digit variable to index into your array of masks to determine the bits that should be set for it and shift them 
        over an appropriate amount combining with the existin display bits.
        - Combining bits here is a bitwise operation of setting all bits that are one in the mask to 1 in the display variable. 
        Use an appropriate bitwise operation to combine the bits, likely a bitwise OR.
        - Repeat this process for the middle and right digits shifting left by appropriate to where the digits should line up.
        - There are several special cases to consider such as leading 0's in a percent should be blanks so nothing should be drawn.
        - Don't forget to set the additional bits like the decimal place, the V/% indicator, and the level bars for the visual indicator. 
        These are low order bits (rightmost).
        - Importantly make code as simple as possible as the target CPU has a limited amount of RAM and longer codes will occupy more RAM. 
        Avoid nesting conditionals very deeply: if/else if/else structures are fine but nesting a conditional within this will be penalized.
    */
    int lights[12] = {0b0111111,    // index  0 = light bit pattern for 0
                      0b0000110,    // index  1 = light bit pattern for 1
                      0b1011011,    // index  2 = light bit pattern for 2
                      0b1001111,    // index  3 = light bit pattern for 3
                      0b1100110,    // index  4 = light bit pattern for 4
                      0b1101101,    // index  5 = light bit pattern for 5
                      0b1111101,    // index  6 = light bit pattern for 6
                      0b0000111,    // index  7 = light bit pattern for 7
                      0b1111111,    // index  8 = light bit pattern for 8
                      0b1101111,    // index  9 = light bit pattern for 9
                      0b0000000,    // index 10 = light bit pattern for blank
                      0b1000000};   // index 11 = light bit pattern for negative

    /*
        volatge is 4 digits and need to extract first 3 digits only (starting from left (thousands place)).
        extract ones place digit to check for rounding up. if ones place digit is greater than or equal to 5,
        then add 1 to tens place digit.

        ex: 4 7 2 3 v
            ^ ^ ^ ^
            | | | |
            | | | +--- ones place
            | | +--- tens place
            | +--- hundreds place
            +--- thousands place 
    */
    short vol_to_display = batt.mlvolts;
    int vol_ones_place = 0; // fourth digit from left
    int vol_tens_place = 0; // third digit from left
    int vol_hundreds_place = 0; // second digit from left
    int vol_thousands_place = 0; // left-most digit 
    vol_ones_place = vol_to_display % 10;
    vol_tens_place = (vol_to_display / 10) % 10;
    vol_hundreds_place = (vol_to_display / 100) % 10;
    vol_thousands_place = (vol_to_display / 1000) % 10;
    if(vol_ones_place >= 5){    // check if ones place digit (right-most) is greater than or equal to 5
        vol_tens_place += 1;    // if so, round up by adding 1 to tens place digit. (for testnum 9)
    }

    /*
        extract each digit from battery percentage one-by-one starting from right-most (ones place).
        right-most digit can simply be extracted by modulus (%) 10. then, check if battery is double digit by checking
        if it's greater than 9, as only then, will we have a middle digit (tens place). if so, divide (/)
        battery percentage by 10, and then modulus (%) 10 to extract middle digit. then, check if battery has a left-most
        digit (hundreds place), by checking if battery percentage is greater than 99. if so, set left-most digit as 1,
        bcus battery percentage cannot be more than 100%.

        ex: 1 0 0 %
            ^ ^ ^
            | | |
            | | +--- ones place
            | +--- tens place
            +--- hundreds place 
    */
    char per_to_display = batt.percent;
    int per_ones_place = 0; // right most digit
    int per_tens_place = 0; // middle digit
    int per_hundreds_place = 0; // left most digit
    per_ones_place = per_to_display % 10;   // gets right most digit
    if(per_to_display > 9){                             // check if battery is double digit               
        per_tens_place = (per_to_display / 10) % 10;    // if so, extract middle digit
    }
    if(per_to_display > 99){                            // check if battery is tripple digit
        per_hundreds_place = 1;                         // if so, set left-most digit as 1, bcus max percent = 100.
    }

    /*
        check if mode is voltage. if so, turn on voltage 'v' and decimal point '.' light. then,
        search lights[] array to find appropriate bit patterns for digits at tens, hundreds,
        and thousands place (ignore ones place). then, bit shift those bit patterns at correct
        indexes of *display. tens place digit starting at index 3, hundreds place digit starting
        at index 10, and thousands place digit starting at index 17.

        to display proper battery level (inside battery), add if-statements to check which range battery falls under.
        |
        +--> logic: first, start by checking whether the battery percent is single, double or tripple digit. once known,
                    then check which range battery falls under. to do this, use seperate if-statements. for ex:
                    if batter is double digit, check which double digit range it falls under.. 29, 49, 69, 89, or 99.
                    whichever range batter falls under, display battery level upto that range. if batter is single digit (< 10),
                    only display level if greater than or equal to 5, else, do not display battery level.

        note: need to shift all bits at once together as doing it one-by-one resets all other bits!!
    */
    int mode_vol = 2;
    int mode_per = 1;
    if(batt.mode == mode_vol){ // mode = 2
        // *display = (1 << 1) | *display;  // turns 'v' light on by setting bit at index 2 to 1.
        // *display = (1 << 2) | *display;  // if mode is vol, then also need decimal point light

        // *display = (1 << 1) | (1 << 2) | 
        //            (lights[vol_tens_place] << 3) | (lights[vol_hundreds_place] << 10) | (lights[vol_thousands_place] << 17);

        if(per_to_display > 99){    // check if battery is tripple digit
            *display = (1 << 1) | (1 << 2) |    // turn on voltage 'v' and decimal '.' light
                       (lights[vol_tens_place] << 3) | (lights[vol_hundreds_place] << 10) | (lights[vol_thousands_place] << 17) |
                       (1 << 24) | (1 << 25) | (1 << 26) | (1 << 27) | (1 << 28);   // display battery level according to range
        }
        else if(per_to_display > 9){    // check if battery is double digit
            if(per_to_display <= 29){   // check battery range
                *display = (1 << 1) | (1 << 2) |    // turn on voltage 'v' and decimal '.' light 
                           (lights[vol_tens_place] << 3) | (lights[vol_hundreds_place] << 10) | (lights[vol_thousands_place] << 17) |   // display voltage
                           (1 << 24);   // display battery level according to range
            }
            else if(per_to_display <= 49){  // check battery range
                *display = (1 << 1) | (1 << 2) |    // turn on voltage 'v' and decimal '.' light
                           (lights[vol_tens_place] << 3) | (lights[vol_hundreds_place] << 10) | (lights[vol_thousands_place] << 17) |   // display voltage
                           (1 << 24) | (1 << 25);   // display battery level according to range
            }
            else if(per_to_display <= 69){  // check battery range
                *display = (1 << 1) | (1 << 2) |    // turn on voltage 'v' and decimal '.' light 
                           (lights[vol_tens_place] << 3) | (lights[vol_hundreds_place] << 10) | (lights[vol_thousands_place] << 17) |   // display voltage
                           (1 << 24) | (1 << 25) | (1 << 26);   // display battery level according to range
            }
            else if(per_to_display <= 89){  // check battery range
                *display = (1 << 1) | (1 << 2) |    // turn on voltage 'v' and decimal '.' light 
                           (lights[vol_tens_place] << 3) | (lights[vol_hundreds_place] << 10) | (lights[vol_thousands_place] << 17) |   // display voltage
                           (1 << 24) | (1 << 25) | (1 << 26) | (1 << 27);   // display battery level according to range
            }
            else if(per_to_display <= 99){  // check battery range
                *display = (1 << 1) | (1 << 2) |    // turn on voltage 'v' and decimal '.' light 
                           (lights[vol_tens_place] << 3) | (lights[vol_hundreds_place] << 10) | (lights[vol_thousands_place] << 17) |   // display voltage
                           (1 << 24) | (1 << 25) | (1 << 26) | (1 << 27) | (1 << 28);   // display battery level according to range
            }
        }
        else if(per_to_display < 10){   // check if battery is single digit
            if(per_to_display >= 5){    // check if battery is within range to display level
                *display = (1 << 1) | (1 << 2) |    // turn on voltage 'v' and decimal '.' light 
                           (lights[vol_tens_place] << 3) | (lights[vol_hundreds_place] << 10) | (lights[vol_thousands_place] << 17) |   // display voltage
                           (1 << 24);   // display battery level according to range
            } else{                     // else, don't display battery level
                *display = (1 << 1) | (1 << 2) |    // turn on voltage 'v' and decimal '.' light 
                           (lights[vol_tens_place] << 3) | (lights[vol_hundreds_place] << 10) | (lights[vol_thousands_place] << 17);    // display voltage
            }
        }

        // *display = (lights[vol_hundreds_place] << 10);   // does not work apparently..
        // *display = (lights[vol_thousands_place] << 17);  // does not work apparently..
    }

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
    if(batt.mode == mode_per){
        // *display = (1 << 0) | *display;  // turns '%' light on by setting bit at index 1 to 1.

        int blank = 10;
        if(per_to_display > 99){    // check if battery is tripple digit
            *display = (1 << 0) |   // turn on percent '%' light
                       (lights[per_ones_place] << 3) | (lights[per_tens_place] << 10) | (lights[per_hundreds_place] << 17) |    // display percent
                       (1 << 24) | (1 << 25) | (1 << 26) | (1 << 27) | (1 << 28);   // display battery level according to range
        }
        else if(per_to_display > 9){    // check if battery is double digit
            if(per_to_display <= 29){   // check battery range
                *display = (1 << 0) |   // turn on percent '%' light 
                           (lights[per_ones_place] << 3) | (lights[per_tens_place] << 10) | (lights[blank] << 17) | // display percent
                           (1 << 24);   // display battery level according to range
            }
            else if(per_to_display <= 49){  // check battery range
                *display = (1 << 0) |   // turn on percent '%' light 
                           (lights[per_ones_place] << 3) | (lights[per_tens_place] << 10) | (lights[blank] << 17) | // display percent
                           (1 << 24) | (1 << 25);   // display battery level according to range
            }
            else if(per_to_display <= 69){  // check battery range
                *display = (1 << 0) |   // turn on percent '%' light 
                           (lights[per_ones_place] << 3) | (lights[per_tens_place] << 10) | (lights[blank] << 17) | // display percent
                           (1 << 24) | (1 << 25) | (1 << 26);   // display battery level according to range
            }
            else if(per_to_display <= 89){  // check battery range
                *display = (1 << 0) |   // turn on percent '%' light 
                           (lights[per_ones_place] << 3) | (lights[per_tens_place] << 10) | (lights[blank] << 17) | // display percent
                           (1 << 24) | (1 << 25) | (1 << 26) | (1 << 27);   // display battery level according to range
            }
            else if(per_to_display <= 99){  // check battery range
                *display = (1 << 0) |   // turn on percent '%' light 
                           (lights[per_ones_place] << 3) | (lights[per_tens_place] << 10) | (lights[blank] << 17) | // display percent
                           (1 << 24) | (1 << 25) | (1 << 26) | (1 << 27) | (1 << 28);   // display battery level according to range
            }
        }
        else if(per_to_display < 10){   // check if battery is single digit
            if(per_to_display >= 5){    // check if battery is within range to display level
                *display = (1 << 0) |   // turn on percent '%' light 
                           (lights[per_ones_place] << 3) | (lights[blank] << 10) | (lights[blank] << 17) |  // display percent
                           (1 << 24);   // display battery level according to range
            } else{                     // else, don't display battery level
                *display = (1 << 0) |   // turn on percent '%' light 
                           (lights[per_ones_place] << 3) | (lights[blank] << 10) | (lights[blank] << 17);   // display percent
            }
        }

        // *display = (lights[per_tens_place] << 10);   // does not work apparently..
        // *display = (lights[per_hundreds_place] << 17);   // does not work apparently..

        // display battery level (logic does not work..)
        // if(per_to_display <= 29 && per_to_display >= 5){
        //     *display = (1 << 24);
        // }
        // else if(per_to_display <= 49 && per_to_display >= 5){
        //     *display = (1 << 24) | (1 << 25);
        // }
        // else if(per_to_display <= 69 && per_to_display >= 5){
        //     *display = (1 << 24) | (1 << 25) | (1 << 26);
        // }
        // else if(per_to_display <= 89 && per_to_display >= 5){
        //     *display = (1 << 24) | (1 << 25) | (1 << 26) | (1 << 27);
        // }
        // else if(per_to_display <= 100 && per_to_display >= 5){
        //     *display = (1 << 24) | (1 << 25) | (1 << 26) | (1 << 27) | (1 << 27);
        // }
    }
    return 0;
}
// Alters the bits of integer pointed to by 'display' to reflect the
// data in struct param 'batt'.  Does not assume any specific bit
// pattern stored at 'display' and completely resets all bits in it on
// successfully completing.  Selects either to show Volts (mode=1) or
// Percent (mode=2). If Volts are displayed, only displays 3 digits
// rounding the lowest digit up or down appropriate to the last digit.
// Calculates each digit to display changes bits at 'display' to show
// the volts/percent according to the pattern for each digit. Modifies
// additional bits to show a decimal place for volts and a 'V' or '%'
// indicator appropriate to the mode. In both modes, places bars in
// the level display as indicated by percentage cutoffs in provided
// diagrams. This function DOES NOT modify any global variables but
// may access global variables. Always returns 0.
// 
// CONSTRAINT: Limit the complexity of code as much as possible. Do
// not use deeply nested conditional structures. Seek to make the code
// as short, and simple as possible. Code longer than 65 lines may be
// penalized for complexity.

int batt_update(){
    //batt_t *batt_ptr = NULL;
    batt_t batt;
    //int *display = 0;
    if(set_batt_from_ports(&batt) != 0){
        return 1;   // indicate error
    }
    if(set_display_from_batt(batt, &BATT_DISPLAY_PORT) != 0){
        return 1;   // indicate error
    }
    return 0;   // indicate success
}
// Called to update the battery meter display.  Makes use of
// set_batt_from_ports() and set_display_from_batt() to access battery
// voltage sensor then set the display. Checks these functions and if
// they indicate an error, does NOT change the display.  If functions
// succeed, modifies BATT_DISPLAY_PORT to show current battery level.
// 
// CONSTRAINT: Does not allocate any heap memory as malloc() is NOT
// available on the target microcontroller.  Uses stack and global
// memory only.