`timescale 1ns/1ps
module kv_append_controller import kvp_pkg::*; ( //NEEDS FIXING
            input logic clk, rst_n,
            // From top
            input logic append_valid,
            output logic append_ready,
            input logic [WORD_W-1:0] k_data,
            input logic [WORD_W-1:0] v_data,
            output logic append_done,
            output logic append_error,

            // Allocator
            output logic alloc_req,
            input logic alloc_ok,
            input logic alloc_error,
            input logic [PAGE_W - 1:0] alloc_ppage,
            output logic free_en,
            output logic [PAGE_W - 1:0] free_ppage,


            // Kv_metadata_manager
            output token_req,
            input [PAGE_W - 1:0] logical_page,
            input [OFFSET_W - 1:0] offset,
            
            // Page table

            output logic pt_wr_en,
            output logic [PAGE_W - 1:0] pt_wr_lpage,
            output logic [PAGE_W - 1:0] pt_wr_ppage,
            input logic [PAGE_W - 1:0] pt_lookup_ppage,
            input logic pt_lookup_valid,

            // KV_memory_interface
            output logic req_valid,
            output logic req_write,
            output logic [ADDR_W - 1: 0] req_addr,
            output logic [WORD_W - 1: 0] req_data_k,
            output logic [WORD_W - 1: 0] req_data_v,
            input logic req_ready
        );

    typedef enum logic [2:0] {
        IDLE, 
        CHECK, 
        ALLOCATE, 
        WRITE, 
        COMMIT, 
        FREE, 
        ERROR} state_t;
    state_t state, next_state;

    logic [WORD_W-1:0] k_hold, v_hold;
    logic [ADDR_W-1:0] wr_addr;

    kv_address_generator addr_machine (
        .clk(clk), 
        .rst_n(rst_n), 
        .physical_page(pt_lookup_ppage),
        .offset(offset),
        .addr(wr_addr));

    always_ff @(posedge clk, negedge rst_n) begin
        if(!rst_n) begin
            state <= IDLE;
            k_hold <= '0;
            v_hold <= '0;
        end else begin
            state <= next_state;
            if (state == IDLE && append_valid) begin
                k_hold <= k_data;
                v_hold <= v_data;
            end
        end
    end
    
    // next state logic
    always_comb begin
        next_state = state;
        case(state)
            IDLE: begin
                if (append_valid) begin
                    next_state = CHECK;
                end
            end
            CHECK: begin
                if (offset == '0) begin
                    next_state = ALLOCATE;
                end else if (pt_lookup_valid) begin
                    next_state = WRITE;
                end
            end
            ALLOCATE: begin
                if(alloc_ok) begin
                    next_state = WRITE;
                end else begin
                    next_state = ERROR;
                end
            end
            WRITE: begin
                if(req_ready) begin
                    next_state = DONE;
                end
            end
            DONE: begin
                next_state = IDLE;
            end
            ERROR: begin
                next_state = IDLE;
            end
            default: begin
                next_state = IDLE;
            end
        endcase
    end

    // signal output assignments
    always_comb begin
        append_ready = (state == IDLE);
        append_done = (state == DONE);
        append_error = (state == ERROR);

        alloc_req = (state == ALLOCATE);
        free_en = logical_page;
        free_ppage = alloc_ppage;

        pt_wr_en = (state == ALLOCATE) && alloc_ok;
        pt_wr_lpage = logical_page;
        pt_wr_ppage = alloc_ppage;

        req_valid = (state == WRITE);
        req_write = 1'b1;
        req_addr = wr_addr;
        req_data_k = k_hold;
        req_data_v = v_hold;

        token_req = (state == WRITE) && req_ready;
    end

    `ifndef SYNTHESIS
        // Protocol checks
        always @(posedge clk) if (rst_n) begin
            if (state == WRITE && !pt_lookup_valid)
                $error("kv_append_controller: writing through an unmapped page (lpage %0d)", logical_page);
            if (alloc_ok && alloc_error)
                $error("kv_append_controller: allocator reported ok and error together");
            if (pt_wr_en && req_valid)
                $error("kv_append_controller: page table write and memory write in the same cycle");
        end
    `endif

endmodule
