// ============================================================================
// uart_rx_tx.v
// UART 8N1 (8 bits de datos, sin paridad, 1 bit de paro) para comunicar la
// FPGA con el ESP32, que a su vez se comunica con la app por WiFi.
//
//   Recepción : cuando llega un byte completo, rx_dato tiene el byte y
//               rx_valido da un pulso de 1 ciclo.
//   Transmisión: si tx_ocupado = 0, poner el byte en tx_dato y dar un pulso
//               en tx_iniciar. tx_ocupado vale 1 mientras se transmite.
// ============================================================================
module uart_rx_tx #(
    parameter CLK_HZ = 50_000_000,
    parameter BAUD   = 115_200
)(
    input  wire       clk,
    input  wire       reset,
    // Recepción (viene del TX del ESP32)
    input  wire       rx,
    output reg  [7:0] rx_dato,
    output reg        rx_valido,
    // Transmisión (va al RX del ESP32)
    input  wire [7:0] tx_dato,
    input  wire       tx_iniciar,
    output reg        tx,
    output reg        tx_ocupado
);

    localparam CICLOS_BIT = CLK_HZ / BAUD;   // 434 ciclos a 50 MHz / 115200
    localparam MEDIO_BIT  = CICLOS_BIT / 2;

    // =========================== RECEPTOR ===================================
    localparam R_ESPERA = 2'd0;
    localparam R_INICIO = 2'd1;
    localparam R_DATOS  = 2'd2;
    localparam R_PARO   = 2'd3;

    reg        rx_s1, rx_s2;      // sincronizador
    reg [1:0]  rx_est;
    reg [15:0] rx_cnt;
    reg [2:0]  rx_bit;
    reg [7:0]  rx_reg;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            rx_s1     <= 1'b1;
            rx_s2     <= 1'b1;
            rx_est    <= R_ESPERA;
            rx_cnt    <= 16'd0;
            rx_bit    <= 3'd0;
            rx_reg    <= 8'h00;
            rx_dato   <= 8'h00;
            rx_valido <= 1'b0;
        end
        else begin
            rx_s1     <= rx;
            rx_s2     <= rx_s1;
            rx_valido <= 1'b0;

            case (rx_est)
                R_ESPERA: begin
                    rx_cnt <= 16'd0;
                    if (!rx_s2)                      // flanco de bajada = bit de inicio
                        rx_est <= R_INICIO;
                end

                R_INICIO: begin                      // espera a la mitad del bit de inicio
                    if (rx_cnt == MEDIO_BIT - 1) begin
                        rx_cnt <= 16'd0;
                        if (!rx_s2) begin
                            rx_est <= R_DATOS;
                            rx_bit <= 3'd0;
                        end
                        else
                            rx_est <= R_ESPERA;      // fue ruido
                    end
                    else
                        rx_cnt <= rx_cnt + 1'b1;
                end

                R_DATOS: begin                       // muestrea a la mitad de cada bit
                    if (rx_cnt == CICLOS_BIT - 1) begin
                        rx_cnt <= 16'd0;
                        rx_reg <= {rx_s2, rx_reg[7:1]};   // LSB primero
                        if (rx_bit == 3'd7)
                            rx_est <= R_PARO;
                        else
                            rx_bit <= rx_bit + 1'b1;
                    end
                    else
                        rx_cnt <= rx_cnt + 1'b1;
                end

                R_PARO: begin
                    if (rx_cnt == CICLOS_BIT - 1) begin
                        rx_cnt <= 16'd0;
                        rx_est <= R_ESPERA;
                        if (rx_s2) begin             // bit de paro correcto
                            rx_dato   <= rx_reg;
                            rx_valido <= 1'b1;
                        end
                    end
                    else
                        rx_cnt <= rx_cnt + 1'b1;
                end
            endcase
        end
    end

    // ========================== TRANSMISOR ==================================
    reg [15:0] tx_cnt;
    reg [3:0]  tx_bit;     // 0 = inicio, 1..8 = datos, 9 = paro
    reg [9:0]  tx_reg;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            tx         <= 1'b1;
            tx_ocupado <= 1'b0;
            tx_cnt     <= 16'd0;
            tx_bit     <= 4'd0;
            tx_reg     <= 10'h3FF;
        end
        else begin
            if (!tx_ocupado) begin
                tx <= 1'b1;
                if (tx_iniciar) begin
                    tx_reg     <= {1'b1, tx_dato, 1'b0};   // {paro, datos, inicio}
                    tx         <= 1'b0;                    // bit de inicio
                    tx_ocupado <= 1'b1;
                    tx_cnt     <= 16'd0;
                    tx_bit     <= 4'd0;
                end
            end
            else begin
                if (tx_cnt == CICLOS_BIT - 1) begin
                    tx_cnt <= 16'd0;
                    if (tx_bit == 4'd9) begin
                        tx_ocupado <= 1'b0;                // terminó el bit de paro
                        tx         <= 1'b1;
                    end
                    else begin
                        tx     <= tx_reg[1];               // siguiente bit
                        tx_reg <= {1'b1, tx_reg[9:1]};
                        tx_bit <= tx_bit + 1'b1;
                    end
                end
                else
                    tx_cnt <= tx_cnt + 1'b1;
            end
        end
    end

endmodule
