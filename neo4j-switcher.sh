#! /bin/bash


# Neo4j Database Switcher for Community Edition


NEO4J_CONF="/etc/neo4j/neo4j.conf"
NEO4J_DATA_ROOT="/var/lib/neo4j/data"
NEO4J_DATA="${NEO4J_DATA_ROOT}/databases"


# Defind output color
RED="\033[0;31m"
GREEN="\033[0;32m"
YELLOW="\033[1;33m"
NC="\033[0m" # no color

sudo mkdir -p "$NEO4J_DATA"

# Func to show current DB
current_database() {
    current_db=$(grep -E "^initial.dbms.default_database=" $NEO4J_CONF 2>/dev/null | cut -d'=' -f2)
    if [ -z "$current_db" ]; then
        current_db="neo4j"
    fi
    echo -e "Current active databases: ${GREEN}$current_db${NC}"
}

# Func to list existing DB
list_databases() {
    echo -e "${GREEN}Available databases:${NC}"
    echo "-------------------"
    
    # Get current active database
    current_db=$(grep -E "^initial.dbms.default_database=" $NEO4J_CONF 2>/dev/null | cut -d'=' -f2)
    if [ -z "$current_db" ]; then
        current_db="neo4j"  # Default if not set
    fi
    
    # List all database directories
    if [ -d "$NEO4J_DATA" ]; then
        # Use find to handle empty directories gracefully
        db_count=0
        while IFS= read -r db_path; do
            if [ -n "$db_path" ]; then
                db=$(basename "$db_path")
                db_count=$((db_count + 1))
                if [ "$db" = "$current_db" ]; then
                    echo -e "  * ${GREEN}$db${NC} (currently active)"
                else
                    echo "  * $db"
                fi
            fi
        done < <(find "$NEO4J_DATA" -maxdepth 1 -type d ! -path "$NEO4J_DATA" 2>/dev/null)
        
        if [ $db_count -eq 0 ]; then
            echo "  No databases found in $NEO4J_DATA"
            echo "  Neo4j will create the default database on first start"
        fi
    else
        echo "  Database directory does not exist: $NEO4J_DATA"
        echo "  Neo4j will create it on first start"
    fi
    
    echo -e "\nCurrent active database: ${GREEN}$current_db${NC}"
}


backup_database() {
    local db_name=$1
    local backup_dir="$HOME/neo4j_backups"
    
    if [ -z "$db_name" ]; then
        # Backup current database
        db_name=$(grep -E "^initial.dbms.default_database=" $NEO4J_CONF 2>/dev/null | cut -d'=' -f2)
        if [ -z "$db_name" ]; then
            db_name="neo4j"
        fi
    fi
    
    mkdir -p "$backup_dir"
    timestamp=$(date +%Y%m%d_%H%M%S)
    backup_file="$backup_dir/${db_name}_${timestamp}.tar.gz"
    
    echo -e "${YELLOW}Backing up database: $db_name${NC}"
    
    # Stop Neo4j for consistent backup
    echo "Stopping Neo4j..."
    sudo systemctl stop neo4j
    
    # Check multiple possible locations for the database
    db_path=""
    if [ -d "$NEO4J_DATA/$db_name" ]; then
        db_path="$NEO4J_DATA/$db_name"
    elif [ -d "$NEO4J_DATA_ROOT/databases/$db_name" ]; then
        db_path="$NEO4J_DATA_ROOT/databases/$db_name"
    elif [ -d "$NEO4J_DATA_ROOT/dbms" ]; then
        # For newer Neo4j versions, check in dbms directory
        echo "Checking for database in dbms structure..."
        db_path="$NEO4J_DATA_ROOT"
    fi
    
    # Create backup
    if [ -n "$db_path" ]; then
        echo "Found database at: $db_path"
        if [ "$db_path" = "$NEO4J_DATA_ROOT" ]; then
            # Backup entire data directory for safety
            sudo tar -czf "$backup_file" -C "$(dirname $NEO4J_DATA_ROOT)" "$(basename $NEO4J_DATA_ROOT)"
        else
            sudo tar -czf "$backup_file" -C "$(dirname $db_path)" "$(basename $db_path)"
        fi
        sudo chown $USER:$USER "$backup_file"
        echo -e "${GREEN}Backup created: $backup_file${NC}"
        echo -e "Size: $(du -h $backup_file | cut -f1)"
    else
        echo -e "${RED}Database not found. Checking available databases:${NC}"
        echo "Looking in: $NEO4J_DATA_ROOT"
        sudo ls -la "$NEO4J_DATA_ROOT/" 2>/dev/null || echo "Data directory not accessible"
        
        # Try to backup the entire data directory as fallback
        if [ -d "$NEO4J_DATA_ROOT" ]; then
            echo -e "${YELLOW}Backing up entire Neo4j data directory instead...${NC}"
            backup_file="$backup_dir/neo4j_full_${timestamp}.tar.gz"
            sudo tar -czf "$backup_file" -C "$(dirname $NEO4J_DATA_ROOT)" "$(basename $NEO4J_DATA_ROOT)"
            sudo chown $USER:$USER "$backup_file"
            echo -e "${GREEN}Full backup created: $backup_file${NC}"
        fi
    fi
    
    # Restart Neo4j
    echo "Starting Neo4j..."
    sudo systemctl start neo4j
}


switch_database() {
    local new_db=$1

    if [ -z "$new_db" ]; then  # Fixed: removed $ before "new_db"
        echo -e "${RED}Error: Please specify a database name${NC}"
        echo "Usage: $0 switch <database_name>"
        return 1
    fi

    echo -e "${YELLOW}Switching to database: $new_db${NC}"

    # Stop Neo4j
    echo "Stopping Neo4j..."
    sudo systemctl stop neo4j

    # Backup config
    echo "Backing up configuration..."
    sudo cp $NEO4J_CONF ${NEO4J_CONF}.backup.$(date +%Y%m%d_%H%M%S)

    # Update or add the database configuration
    echo "Updating configuration..."
    if grep -q "^initial.dbms.default_database=" $NEO4J_CONF; then
        echo "  Updating existing database setting..."
        sudo sed -i "s/^initial.dbms.default_database=.*/initial.dbms.default_database=$new_db/" $NEO4J_CONF

    elif grep -q "^#initial.dbms.default_database=" $NEO4J_CONF; then
        echo "  Uncommenting and setting database..."
        # Fixed: Added # at the beginning of the pattern
        sudo sed -i "s/^#initial.dbms.default_database=.*/initial.dbms.default_database=$new_db/" $NEO4J_CONF

    else
        echo "  Adding new database setting..."
        sudo sed -i "/# The name of the default database/a initial.dbms.default_database=$new_db" $NEO4J_CONF
    fi

    # Verify the change was made
    echo "Verifying configuration change..."
    grep "^initial.dbms.default_database=" $NEO4J_CONF || echo "WARNING: Database setting may not have been applied!"

    # Start Neo4j
    echo "Starting Neo4j with database: $new_db"
    sudo systemctl start neo4j

    echo "Waiting for Neo4j to start..."
    sleep 8  # Give it a bit more time

    if sudo systemctl is-active --quiet neo4j; then
        echo -e "${GREEN}Successfully switched to database: $new_db${NC}"
        echo -e "Access Neo4j at: ${GREEN}http://localhost:7474${NC}"

        if [ ! -d "$NEO4J_DATA/$new_db" ]; then
            echo -e "${YELLOW}Note: This appears to be a new database.${NC}"
            echo "Neo4j will create it on first access."
            echo "Use your existing password (the one you set for neo4j database)"
        fi
    else
        echo -e "${RED}Error: Neo4j failed to start. Check logs:${NC}"
        echo "sudo journalctl -u neo4j -n 50"
    fi
}

create_database() {
    local database_name=$1

    if [ -z "$database_name" ]; then
        echo -e "${RED}Error: Please specify a database name${NC}"
        echo "Usage: $0 create <database_name>"
        return 1
    fi

    clean_name=$(echo "$database_name" | sed 's/[^a-zA-Z0-9_]/_/g' | tr '[:upper:]' '[:lower:]')

    echo -e "${YELLOW}Creating new project database: $clean_name${NC}"
    switch_database "$clean_name"
}


diagnose_neo4j() {
    echo -e "${GREEN}Neo4j Installation Diagnostic${NC}"
    echo "=============================="
    echo ""
    echo "Configuration file: $NEO4J_CONF"
    echo "Expected data root: $NEO4J_DATA_ROOT"
    echo "Expected databases: $NEO4J_DATA"
    echo ""
    
    echo -e "${YELLOW}Actual Neo4j data structure:${NC}"
    echo "----------------------------"
    if [ -d "$NEO4J_DATA_ROOT" ]; then
        sudo ls -la "$NEO4J_DATA_ROOT/" 2>/dev/null || echo "Cannot access $NEO4J_DATA_ROOT"
    else
        echo -e "${RED}Data directory does not exist: $NEO4J_DATA_ROOT${NC}"
    fi
    
    echo ""
    echo -e "${YELLOW}Looking for databases:${NC}"
    if [ -d "$NEO4J_DATA_ROOT" ]; then
        echo "In $NEO4J_DATA_ROOT/databases/:"
        sudo ls -la "$NEO4J_DATA_ROOT/databases/" 2>/dev/null || echo "  No databases directory"
        
        echo ""
        echo "Database directories found:"
        sudo find "$NEO4J_DATA_ROOT" -type d \( -name "neo4j" -o -name "system" \) 2>/dev/null | head -10
    fi
    
    echo ""
    echo -e "${YELLOW}Current configuration:${NC}"
    echo "Server directories:"
    grep -E "^server.directories" $NEO4J_CONF 2>/dev/null | head -10
    echo ""
    echo "Default database:"
    grep -E "^initial.dbms.default_database" $NEO4J_CONF 2>/dev/null || echo "  Not explicitly set (using default: neo4j)"
    
    echo ""
    echo -e "${YELLOW}Neo4j Service Status:${NC}"
    systemctl status neo4j --no-pager | head -10
}

case "$1" in
    list|ls)
        list_databases
        ;;
    current)
        current_database
        ;;
    backup)
        backup_database "$2"
        ;;
    switch_database|switch)
        switch_database "$2"
        ;;
    create_database|create)
        create_database "$2"
        ;;
    diagnos)
        diagnose_neo4j
        ;;
    *)
        echo "Neo4j Database Manager for Community Edition"
        echo "============================================"
        echo ''
        echo "Usage: $0 {command} [options]"
        echo ''
        echo "Commands:"
        echo "  current             - Show current active database"
        echo "  list, ls            - List all available databases"
        echo "  backup [name]       - Backup a database (current if not specified)"
        echo ''
        ;;
esac