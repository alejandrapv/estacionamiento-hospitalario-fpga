// ============================================================================
// tb_sistema_principal.v
// Testbench para Active-HDL (o ModelSim/Questa).
//
// Simula la app (manda comandos por UART como lo haría el ESP32), los
// sensores de los cajones y la entrada, y revisa automáticamente que el
// sistema responda bien. Al final imprime cuántos errores hubo.
//
// Para que la simulación sea rápida se usa un reloj "lento":
//   1 segundo simulado = 4000 ciclos de reloj (en la tarjeta real son 50 M).
// Así los 30 s de la reserva se simulan en unos milisegundos.
//
// En Active-HDL: agrega TODOS los .v al diseño, compílalos, pon
// tb_sistema_principal como top-level, inicializa la simulación y corre
// "run -all". Los resultados salen en la consola.
// ============================================================================
`timescale 1ns/1ps

module tb_sistema_principal;

    // ---------------- parámetros acelerados para simulación -----------------
    localparam CLK_HZ        = 1_000_000;
    localparam BAUD          = 100_000;
    localparam CICLOS_BIT    = CLK_HZ / BAUD;     // 10 ciclos por bit
    localparam CICLOS_8HZ    = 500;
    localparam CICLOS_SEG    = CICLOS_8HZ * 8;    // 4000 ciclos = 1 "segundo"
    localparam CICLOS_FILTRO = 20;
    localparam SEG_RESERVA   = 30;
    localparam SEG_VERIF     = 10;

    localparam DISPONIBLE  = 3'd0;
    localparam RESERVADO   = 3'd1;
    localparam VERIFICANDO = 3'd2;
    localparam OCUPADO     = 3'd3;
    localparam ALERTA      = 3'd4;

    // ---------------- señales ----------------
    reg clk = 1'b0;
    always #10 clk = ~clk;

    reg  [1:0]  key = 2'b10;      // KEY0 presionado (reset), KEY1 suelto
    reg  [9:0]  sw  = 10'd0;
    wire [9:0]  ledr;
    wire [7:0]  hex0, hex1, hex2, hex3, hex4, hex5;
    wire [35:0] gpio;

    reg [3:0] sensores_n = 4'b1111;   // activo en bajo: 1 = no hay auto
    reg       entrada_n  = 1'b1;
    reg       salida_n   = 1'b1;
    reg       esp_tx     = 1'b1;      // línea TX del "ESP32"

    assign gpio[3:0] = sensores_n;
    assign gpio[4]   = entrada_n;
    assign gpio[5]   = salida_n;
    assign gpio[6]   = esp_tx;

    wire fpga_tx = gpio[7];
    wire buzzer  = gpio[8];

    // ---------------- diseño bajo prueba ----------------
    sistema_principal #(
        .CLK_HZ           (CLK_HZ),
        .BAUD             (BAUD),
        .CICLOS_8HZ       (CICLOS_8HZ),
        .CICLOS_FILTRO    (CICLOS_FILTRO),
        .SEG_RESERVA      (SEG_RESERVA),
        .SEG_VERIFICACION (SEG_VERIF),
        .ANODO_COMUN      (0)          // el testbench revisa los colores en lógica positiva
    ) dut (
        .MAX10_CLK1_50 (clk),
        .KEY           (key),
        .SW            (sw),
        .LEDR          (ledr),
        .HEX0          (hex0),
        .HEX1          (hex1),
        .HEX2          (hex2),
        .HEX3          (hex3),
        .HEX4          (hex4),
        .HEX5          (hex5),
        .GPIO          (gpio)
    );

    // ========================================================================
    // Tareas de ayuda
    // ========================================================================
    integer errores = 0;

    task esperar;
        input integer ciclos;
        begin
            repeat (ciclos) @(posedge clk);
        end
    endtask

    task esperar_seg;
        input integer s;
        begin
            repeat (s * CICLOS_SEG) @(posedge clk);
        end
    endtask

    // Manda un byte por UART (como el ESP32)
    task enviar_byte;
        input [7:0] b;
        integer n;
        begin
            esp_tx = 1'b0;                              // inicio
            repeat (CICLOS_BIT) @(posedge clk);
            for (n = 0; n < 8; n = n + 1) begin         // datos, LSB primero
                esp_tx = b[n];
                repeat (CICLOS_BIT) @(posedge clk);
            end
            esp_tx = 1'b1;                              // paro
            repeat (CICLOS_BIT) @(posedge clk);
        end
    endtask

    // Manda un comando de hasta 4 caracteres + '\n'
    task enviar_cmd;
        input [8*4-1:0] s;
        input integer   largo;
        integer q;
        begin
            $display("%0t ns   APP  -> FPGA : %0s", $time, s);
            for (q = largo - 1; q >= 0; q = q - 1)
                enviar_byte(s[8*q +: 8]);
            enviar_byte(8'h0A);
            esperar(20);
        end
    endtask

    task revisar_estado;
        input integer      k;
        input [2:0]        esperado;
        input [8*70-1:0]   texto;
        reg   [2:0]        actual;
        begin
            actual = dut.estados >> (3*k);
            if (actual === esperado)
                $display("               OK     %0s", texto);
            else begin
                $display("               ERROR  %0s  (C%0d: esperado %0d, obtenido %0d)",
                         texto, k+1, esperado, actual);
                errores = errores + 1;
            end
        end
    endtask

    task revisar;
        input            condicion;
        input [8*70-1:0] texto;
        begin
            if (condicion === 1'b1)
                $display("               OK     %0s", texto);
            else begin
                $display("               ERROR  %0s", texto);
                errores = errores + 1;
            end
        end
    endtask

    // ========================================================================
    // "App": imprime todo lo que la FPGA manda por UART
    // ========================================================================
    reg [8*8-1:0] linea;
    reg [7:0]     byte_rx;
    integer       bi;

    initial begin
        linea = 0;
        forever begin
            @(negedge fpga_tx);                          // bit de inicio
            repeat (CICLOS_BIT/2) @(posedge clk);        // mitad del bit
            for (bi = 0; bi < 8; bi = bi + 1) begin
                repeat (CICLOS_BIT) @(posedge clk);
                byte_rx[bi] = fpga_tx;
            end
            repeat (CICLOS_BIT) @(posedge clk);          // bit de paro
            if (byte_rx == 8'h0A) begin
                $display("%0t ns   FPGA -> APP  : %0s", $time, linea);
                linea = 0;
            end
            else
                linea = {linea[8*7-1:0], byte_rx};
        end
    end

    // Detecta si el buzzer sonó
    reg buzzer_sono = 1'b0;
    always @(posedge buzzer) buzzer_sono = 1'b1;

    // Por si algo se traba
    initial begin
        #50_000_000;
        $display("TIEMPO LIMITE ALCANZADO");
        $finish;
    end

    // ========================================================================
    // Escenarios de prueba
    // ========================================================================
    reg [7:0] id_c2;

    initial begin
        $display("==============================================================");
        $display(" Simulacion: estacionamiento hospitalario (DE10-Lite)");
        $display(" 1 segundo simulado = %0d ciclos de reloj", CICLOS_SEG);
        $display("==============================================================");

        esperar(50);
        key[0] = 1'b1;          // suelta el reset
        esperar(4000);          // la FPGA reporta el estado inicial

        // ---------------------------------------------------------------
        $display("\n--- 1) El usuario 05 aparta C1 desde la app");
        enviar_cmd("R105", 4);
        revisar_estado(0, RESERVADO, "C1 apartado");
        revisar(gpio[12:10] === 3'b011, "LED de C1 en amarillo (R=1 G=1 B=0)");
        revisar(gpio[21:19] === 3'b100, "LED de C4 (ambulancias) en azul");

        // ---------------------------------------------------------------
        $display("\n--- 2) Otro usuario (07) intenta apartar C1");
        enviar_cmd("R107", 4);
        revisar_estado(0, RESERVADO, "Rechazado: C1 sigue apartado por 05 (X1O)");

        // ---------------------------------------------------------------
        $display("\n--- 3) El usuario 05 intenta apartar un segundo lugar");
        enviar_cmd("R205", 4);
        revisar_estado(1, DISPONIBLE, "Rechazado: solo 1 reserva por usuario (X2U)");

        // ---------------------------------------------------------------
        $display("\n--- 4) Alguien intenta apartar el cajon de ambulancias");
        enviar_cmd("R409", 4);
        revisar_estado(3, DISPONIBLE, "Rechazado: C4 es exclusivo de ambulancias (X4B)");

        // ---------------------------------------------------------------
        $display("\n--- 5) Llega a C1 el auto que lo aparto");
        sensores_n[0] = 1'b0;  esperar(100);
        revisar_estado(0, VERIFICANDO, "C1 detecta un auto y espera identificacion");
        enviar_cmd("V105", 4);
        revisar_estado(0, OCUPADO, "Coincide con la reserva: C1 ocupado");
        revisar(gpio[12:10] === 3'b001, "LED de C1 en rojo");

        // ---------------------------------------------------------------
        $display("\n--- 6) El usuario 07 aparta C2, pero se mete otro auto (09)");
        enviar_cmd("R207", 4);
        revisar_estado(1, RESERVADO, "C2 apartado por 07");
        sensores_n[1] = 1'b0;  esperar(100);
        enviar_cmd("V209", 4);
        revisar_estado(1, ALERTA, "El auto 09 no es el que aparto: ALERTA en C2");
        buzzer_sono = 1'b0;
        esperar_seg(1);
        revisar(buzzer_sono, "El buzzer suena");
        revisar(ledr[5] === 1'b1, "LEDR5 marca alerta en C2");
        enviar_cmd("K2", 2);
        revisar_estado(1, OCUPADO, "Seguridad atendio la alerta (K2)");
        sensores_n[1] = 1'b1;  esperar(100);
        revisar_estado(1, DISPONIBLE, "El auto infractor se va: C2 disponible");

        // ---------------------------------------------------------------
        $display("\n--- 7) El usuario 0A aparta C3 y nunca llega (30 s)");
        enviar_cmd("R30A", 4);
        revisar_estado(2, RESERVADO, "C3 apartado por 0A");
        esperar_seg(SEG_RESERVA / 2);
        revisar_estado(2, RESERVADO, "A los 15 s sigue apartado");
        esperar_seg(SEG_RESERVA / 2 + 2);
        revisar_estado(2, DISPONIBLE, "Se acabaron los 30 s: C3 se libera solo");

        // ---------------------------------------------------------------
        $display("\n--- 8) Llega un auto a C3 apartado y nadie se identifica");
        enviar_cmd("R30A", 4);
        sensores_n[2] = 1'b0;  esperar(100);
        revisar_estado(2, VERIFICANDO, "C3 esperando identificacion");
        esperar_seg(SEG_VERIF + 1);
        revisar_estado(2, ALERTA, "Pasaron 10 s sin identificarse: ALERTA en C3");
        sensores_n[2] = 1'b1;  esperar(100);
        revisar_estado(2, DISPONIBLE, "El auto se va: C3 disponible");

        // ---------------------------------------------------------------
        $display("\n--- 9) Un auto entra a C3 apartado y se va sin identificarse");
        enviar_cmd("R30C", 4);
        sensores_n[2] = 1'b0;  esperar(100);
        revisar_estado(2, VERIFICANDO, "C3 esperando identificacion");
        sensores_n[2] = 1'b1;  esperar(100);
        revisar_estado(2, RESERVADO, "Se fue: la reserva de 0C sigue vigente");
        enviar_cmd("C30C", 4);
        revisar_estado(2, DISPONIBLE, "El titular 0C cancela su reserva");

        // ---------------------------------------------------------------
        $display("\n--- 10) Un auto se estaciona en un lugar libre sin apartar");
        sensores_n[1] = 1'b0;  esperar(100);
        revisar_estado(1, OCUPADO, "Lugar libre: pasa directo a ocupado");
        sensores_n[1] = 1'b1;  esperar(100);
        revisar_estado(1, DISPONIBLE, "Se va: C2 disponible");

        // ---------------------------------------------------------------
        $display("\n--- 11) Llega una ambulancia a C4");
        sensores_n[3] = 1'b0;  esperar(100);
        revisar_estado(3, VERIFICANDO, "C4 detecta vehiculo y verifica");
        enviar_cmd("V4FF", 4);
        revisar_estado(3, OCUPADO, "Es ambulancia (FF): C4 ocupado");
        sensores_n[3] = 1'b1;  esperar(100);
        revisar_estado(3, DISPONIBLE, "La ambulancia se va: C4 disponible");

        // ---------------------------------------------------------------
        $display("\n--- 12) Un auto particular se mete al cajon de ambulancias");
        sensores_n[3] = 1'b0;  esperar(100);
        enviar_cmd("V405", 4);
        revisar_estado(3, ALERTA, "Auto 05 en cajon de ambulancias: ALERTA");
        sensores_n[3] = 1'b1;  esperar(100);
        revisar_estado(3, DISPONIBLE, "Se va: C4 disponible");

        // ---------------------------------------------------------------
        $display("\n--- 13) Una ambulancia usa un lugar apartado (prioridad)");
        enviar_cmd("R20B", 4);
        sensores_n[1] = 1'b0;  esperar(100);
        enviar_cmd("V2FF", 4);
        revisar_estado(1, OCUPADO, "La ambulancia tiene prioridad: C2 ocupado sin alerta");
        id_c2 = dut.ids_reserva >> 8;
        revisar(id_c2 === 8'hFF, "C2 queda registrado como ocupado por ambulancia (FF)");
        sensores_n[1] = 1'b1;  esperar(100);

        // ---------------------------------------------------------------
        $display("\n--- 14) Cancelaciones");
        sensores_n[0] = 1'b1;  esperar(100);
        revisar_estado(0, DISPONIBLE, "El auto de C1 se fue");
        enviar_cmd("R10D", 4);
        enviar_cmd("C10E", 4);
        revisar_estado(0, RESERVADO, "Otro usuario no puede cancelar (X1C)");
        enviar_cmd("C10D", 4);
        revisar_estado(0, DISPONIBLE, "El titular cancela: C1 disponible");

        // ---------------------------------------------------------------
        $display("\n--- 15) Contador de entrada y salida");
        repeat (3) begin
            entrada_n = 1'b0;  esperar(100);
            entrada_n = 1'b1;  esperar(100);
        end
        salida_n = 1'b0;  esperar(100);
        salida_n = 1'b1;  esperar(100);
        revisar(dut.autos_dentro === 4'd2,   "Entraron 3 y salio 1: 2 autos dentro");
        revisar(dut.lugares_libres === 4'd2, "Quedan 2 lugares libres");

        // ---------------------------------------------------------------
        $display("\n--- 16) Prueba local con switches + KEY1 (sin app)");
        sw = {2'b00, 6'd5, 2'd1};        // apartar, usuario 05, cajon C2
        key[1] = 1'b0;  esperar(100);
        key[1] = 1'b1;  esperar(100);
        revisar_estado(1, RESERVADO, "SW + KEY1: C2 apartado por 05");
        sw[9:8] = 2'b10;                  // cancelar
        key[1] = 1'b0;  esperar(100);
        key[1] = 1'b1;  esperar(100);
        revisar_estado(1, DISPONIBLE, "SW + KEY1: reserva cancelada");

        // ---------------------------------------------------------------
        $display("\n--- 17) La app pide el estado completo");
        enviar_cmd("S", 1);
        esperar(4000);

        // ---------------------------------------------------------------
        $display("\n==============================================================");
        if (errores == 0)
            $display(" TODAS LAS PRUEBAS PASARON");
        else
            $display(" HUBO %0d ERRORES", errores);
        $display("==============================================================");
        $finish;
    end

endmodule
